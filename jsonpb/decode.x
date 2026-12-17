// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module jsonpb

import encoding.json
import errors
import fmt
import io
import math
import reflect
import strconv
import strings
import time
import "github.com/golang/protobuf/proto"
import "google.golang.org/protobuf/encoding/protojson"
import "google.golang.org/protobuf/proto" as proto_v2
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"

const WRAP_JSON_UNMARSHAL_V2 = false

// UnmarshalNext unmarshals the next JSON object from d into m.
export function unmarshal_next(d: &json::Decoder, m: proto::Message) -> Error {
    return (&Unmarshaler {}).unmarshal_next(d, m)
}

// Unmarshal unmarshals a JSON object from r into m.
export function unmarshal(r: io::Reader, m: proto::Message) -> Error {
    return (&Unmarshaler {}).unmarshal(r, m)
}

// UnmarshalString unmarshals a JSON object from s into m.
export function unmarshal_string(s: string, m: proto::Message) -> Error {
    return (&Unmarshaler {}).unmarshal(strings::new_reader(s), m)
}

// Unmarshaler is a configurable object for converting from a JSON
// representation to a protocol buffer object.
export struct Unmarshaler {
    export allow_unknown_fields: boolean `json:"AllowUnknownFields"`,
    export any_resolver: AnyResolver `json:"AnyResolver"`,
}

// JSONPBUnmarshaler is implemented by protobuf messages that customize the way
// they are unmarshaled from JSON. Messages that implement this should also
// implement JSONPBMarshaler so that the custom format can be produced.
//
// The JSON unmarshaling must follow the JSON to proto specification:
//
//	https://developers.google.com/protocol-buffers/docs/proto3#json
//
// Deprecated: Custom types should implement protobuf reflection instead.
export interface JSONPBUnmarshaler {
    function unmarshal_jsonpb(&Unmarshaler, [byte]) -> Error
}

// Unmarshal unmarshals a JSON object from r into m.
export function (u: &Unmarshaler).unmarshal(r: io::Reader, m: proto::Message) -> Error {
    return u.unmarshal_next(json::new_decoder(r), m)
}

// UnmarshalNext unmarshals the next JSON object from d into m.
export function (u: &Unmarshaler).unmarshal_next(d: &json::Decoder, m: proto::Message) -> Error {
    if m == nil {
        return errors::new("invalid nil message")
    }
    let raw = json::RawMessage {}
    {
        let err = d.decode(&raw)
        if err != nil {
            return err
        }
    }
    {
        let (jsu, ok) = try_as<JSONPBUnmarshaler>(m)
        if ok {
            return jsu.unmarshal_jsonpb(u, raw)
        }
    }
    let mutable mr = proto::message_reflect(m)
    if ((raw as string) == "null") and (mr.descriptor().full_name() != "google.protobuf.Value") {
        return nil
    }
    if WRAP_JSON_UNMARSHAL_V2 {
        let mutable is_empty = true
        mr.range(function(_: protoreflect::FieldDescriptor, _: protoreflect::Value) -> boolean {
            is_empty = false
            return false
        })
        if not is_empty {
            mr = mr.new()
            let dst = proto::message_reflect(m)
            defer mr.range(function(fd: protoreflect::FieldDescriptor, v: protoreflect::Value) -> boolean {
                dst.set(fd, v)
                return true
            })
        }
        let mutable opts = protojson::UnmarshalOptions { discard_unknown: u.allow_unknown_fields }
        if u.any_resolver != nil {
            opts.resolver = AnyResolver_1 { AnyResolver: u.any_resolver }
        }
        return opts.unmarshal(raw, mr.interface())
    } else {
        {
            let err_1 = u.unmarshal_message(mr, raw)
            if err_1 != nil {
                return err_1
            }
        }
        return proto_v2::check_initialized(mr.interface())
    }
}

function (u: &Unmarshaler).unmarshal_message(m: protoreflect::Message, in: [byte]) -> Error {
    let md = m.descriptor()
    let fds = md.fields()
    {
        let (jsu, ok) = try_as<JSONPBUnmarshaler>(proto::message_v1(m.interface()))
        if ok {
            return jsu.unmarshal_jsonpb(u, in)
        }
    }
    if ((in as string) == "null") and (md.full_name() != "google.protobuf.Value") {
        return nil
    }
    when well_known_type(md.full_name()) is {
        "Any" => {
            let json_object: {string: json::RawMessage} = nil
            {
                let mutable err = json::unmarshal(in, &json_object)
                if err != nil {
                    return err
                }
            }
            let (raw_type_url, ok_1) = json_object["@type"]
            if not ok_1 {
                return errors::new("Any JSON doesn't have '@type'")
            }
            let (type_url, mutable err_1) = unquote_string((raw_type_url as string))
            if err_1 != nil {
                return fmt::errorf("can't unmarshal Any's '@type': %q", raw_type_url)
            }
            m.set(fds.by_number(1), protoreflect::value_of_string(type_url))
            let mutable m2: protoreflect::Message = nil
            if u.any_resolver != nil {
                let (mi, mutable err_2) = u.any_resolver.resolve(type_url)
                if err_2 != nil {
                    return err_2
                }
                m2 = proto::message_reflect(mi)
            } else {
                let (mt, mutable err_3) = protoregistry::global_types.find_message_by_url(type_url)
                if err_3 != nil {
                    if err_3 == protoregistry::not_found {
                        return fmt::errorf("could not resolve Any message type: %v", type_url)
                    }
                    return err_3
                }
                m2 = mt.new()
            }
            if well_known_type(m2.descriptor().full_name()) != "" {
                let (raw_value, ok_2) = json_object["value"]
                if not ok_2 {
                    return errors::new("Any JSON doesn't have 'value'")
                }
                {
                    let mutable err_4 = u.unmarshal_message(m2, raw_value)
                    if err_4 != nil {
                        return fmt::errorf("can't unmarshal Any nested proto %v: %v", type_url, err_4)
                    }
                }
            } else {
                json_object.remove("@type")
                let (raw_json, mutable err_5) = json::marshal(json_object)
                if err_5 != nil {
                    return fmt::errorf("can't generate JSON for Any's nested proto to be unmarshaled: %v", err_5)
                }
                {
                    err_5 = u.unmarshal_message(m2, raw_json)
                    if err_5 != nil {
                        return fmt::errorf("can't unmarshal Any nested proto %v: %v", type_url, err_5)
                    }
                }
            }
            let (raw_wire, _tmp) = proto_v2::marshal(m2.interface())
            err_1 = _tmp
            if err_1 != nil {
                return fmt::errorf("can't marshal proto %v into Any.Value: %v", type_url, err_1)
            }
            m.set(fds.by_number(2), protoreflect::value_of_bytes(raw_wire))
            return nil
        }
        "BoolValue" | "BytesValue" | "StringValue" | "Int32Value" | "UInt32Value" | "FloatValue" | "Int64Value" | "UInt64Value" | "DoubleValue" => {
            let fd = fds.by_number(1)
            let (v, mutable err_6) = u.unmarshal_value(m.new_field(fd), in, fd)
            if err_6 != nil {
                return err_6
            }
            m.set(fd, v)
            return nil
        }
        "Duration" => {
            let (v_1, mutable err_7) = unquote_string((in as string))
            if err_7 != nil {
                return err_7
            }
            let (d, _tmp_1) = time::parse_duration(v_1)
            err_7 = _tmp_1
            if err_7 != nil {
                return fmt::errorf("bad Duration: %v", err_7)
            }
            let sec = d.nanoseconds() / 1e9
            let nsec = d.nanoseconds() % 1e9
            m.set(fds.by_number(1), protoreflect::value_of_int64((sec as int64)))
            m.set(fds.by_number(2), protoreflect::value_of_int32((nsec as int32)))
            return nil
        }
        "Timestamp" => {
            let (v_2, mutable err_8) = unquote_string((in as string))
            if err_8 != nil {
                return err_8
            }
            let (t, _tmp_2) = time::parse(time::RFC3339_NANO, v_2)
            err_8 = _tmp_2
            if err_8 != nil {
                return fmt::errorf("bad Timestamp: %v", err_8)
            }
            let sec_1 = t.unix()
            let nsec_1 = t.nanosecond()
            m.set(fds.by_number(1), protoreflect::value_of_int64((sec_1 as int64)))
            m.set(fds.by_number(2), protoreflect::value_of_int32((nsec_1 as int32)))
            return nil
        }
        "Value" => {
            when {
                ((in as string) == "null") => {
                    m.set(fds.by_number(1), protoreflect::value_of_enum(0))
                }
                ((in as string) == "true") => {
                    m.set(fds.by_number(4), protoreflect::value_of_bool(true))
                }
                ((in as string) == "false") => {
                    m.set(fds.by_number(4), protoreflect::value_of_bool(false))
                }
                has_prefix_and_suffix('"', in, '"') => {
                    let (s, mutable err_9) = unquote_string((in as string))
                    if err_9 != nil {
                        return fmt::errorf("unrecognized type for Value %q", in)
                    }
                    m.set(fds.by_number(3), protoreflect::value_of_string(s))
                }
                has_prefix_and_suffix('[', in, ']') => {
                    let v_3 = m.mutable(fds.by_number(6))
                    return u.unmarshal_message(v_3.message(), in)
                }
                has_prefix_and_suffix('{', in, '}') => {
                    let v_4 = m.mutable(fds.by_number(5))
                    return u.unmarshal_message(v_4.message(), in)
                }
                _ => {
                    let (f, mutable err_10) = strconv::parse_float((in as string), 0)
                    if err_10 != nil {
                        return fmt::errorf("unrecognized type for Value %q", in)
                    }
                    m.set(fds.by_number(2), protoreflect::value_of_float64(f))
                }
            }
            return nil
        }
        "ListValue" => {
            let json_array: [json::RawMessage] = nil
            {
                let mutable err_11 = json::unmarshal(in, &json_array)
                if err_11 != nil {
                    return fmt::errorf("bad ListValue: %v", err_11)
                }
            }
            let lv = m.mutable(fds.by_number(1)).list()
            for raw in json_array {
                let ve = lv.new_element()
                {
                    let mutable err_12 = u.unmarshal_message(ve.message(), raw)
                    if err_12 != nil {
                        return err_12
                    }
                }
                lv.append(ve)
            }
            return nil
        }
        "Struct" => {
            let json_object_1: {string: json::RawMessage} = nil
            {
                let mutable err_13 = json::unmarshal(in, &json_object_1)
                if err_13 != nil {
                    return fmt::errorf("bad StructValue: %v", err_13)
                }
            }
            let mv = m.mutable(fds.by_number(1)).map()
            for (key, raw_1) in json_object_1 {
                let kv = protoreflect::value_of(key).map_key()
                let vv = mv.new_value()
                {
                    let mutable err_14 = u.unmarshal_message(vv.message(), raw_1)
                    if err_14 != nil {
                        return fmt::errorf("bad value in StructValue for key %q: %v", key, err_14)
                    }
                }
                mv.set(kv, vv)
            }
            return nil
        }
    }
    let json_object_2: {string: json::RawMessage} = nil
    {
        let mutable err_15 = json::unmarshal(in, &json_object_2)
        if err_15 != nil {
            return err_15
        }
    }
    {
        let mutable i = 0
        while i < fds.len() {
            let fd_1 = fds.get(i)
            if fd_1.is_weak() and fd_1.message().is_placeholder() {
                i += 1
                continue
            }
            let mutable raw_2: json::RawMessage = nil
            let mutable name = (fd_1.name() as string)
            if fd_1.kind() == protoreflect::GROUP_KIND {
                name = (fd_1.message().name() as string)
            }
            {
                let (v_5, ok_3) = json_object_2[name]
                if ok_3 {
                    json_object_2.remove(name)
                    raw_2 = v_5
                }
            }
            name = (fd_1.json_name() as string)
            {
                let (v_6, ok_4) = json_object_2[name]
                if ok_4 {
                    json_object_2.remove(name)
                    raw_2 = v_6
                }
            }
            let field = m.new_field(fd_1)
            if (raw_2 == nil) or (((raw_2 as string) == "null") and not is_singular_well_known_value(fd_1) and not is_singular_jsonpb_unmarshaler(field, fd_1)) {
                i += 1
                continue
            }
            let (v_7, mutable err_16) = u.unmarshal_value(field, raw_2, fd_1)
            if err_16 != nil {
                return err_16
            }
            m.set(fd_1, v_7)
            i += 1
        }
    }
    for (name_1, raw_3) in json_object_2 {
        if not strings::has_prefix(name_1, "[") or not strings::has_suffix(name_1, "]") {
            continue
        }
        let xname = (name_1["[".length()..<name_1.length() - "]".length()] as protoreflect::FullName)
        let (mutable xt, _) = protoregistry::global_types.find_extension_by_name(xname)
        if (xt == nil) and is_message_set(md) {
            (xt, _) = protoregistry::global_types.find_extension_by_name(xname.append("message_set_extension"))
        }
        if xt == nil {
            continue
        }
        json_object_2.remove(name_1)
        let fd_2 = xt.type_descriptor()
        if fd_2.containing_message().full_name() != m.descriptor().full_name() {
            return fmt::errorf("extension field %q does not extend message %q", xname, m.descriptor().full_name())
        }
        let field_1 = m.new_field(fd_2)
        if (raw_3 == nil) or (((raw_3 as string) == "null") and not is_singular_well_known_value(fd_2) and not is_singular_jsonpb_unmarshaler(field_1, fd_2)) {
            continue
        }
        let (v_8, mutable err_17) = u.unmarshal_value(field_1, raw_3, fd_2)
        if err_17 != nil {
            return err_17
        }
        m.set(fd_2, v_8)
    }
    if not u.allow_unknown_fields and (json_object_2.length() > 0) {
        for name_2 in json_object_2.keys() {
            return fmt::errorf("unknown field %q in %v", name_2, md.full_name())
        }
    }
    return nil
}

function is_singular_well_known_value(fd: protoreflect::FieldDescriptor) -> boolean {
    if fd.cardinality() == protoreflect::REPEATED {
        return false
    }
    {
        let md = fd.message()
        if md != nil {
            return md.full_name() == "google.protobuf.Value"
        }
    }
    {
        let ed = fd.enum()
        if ed != nil {
            return ed.full_name() == "google.protobuf.NullValue"
        }
    }
    return false
}

function is_singular_jsonpb_unmarshaler(v: protoreflect::Value, fd: protoreflect::FieldDescriptor) -> boolean {
    if (fd.message() != nil) and (fd.cardinality() != protoreflect::REPEATED) {
        let (_, ok) = try_as<JSONPBUnmarshaler>(proto::message_v1(v.interface()))
        return ok
    }
    return false
}

function (u: &Unmarshaler).unmarshal_value(v: protoreflect::Value, in: [byte], fd: protoreflect::FieldDescriptor) -> (protoreflect::Value, Error) {
    when {
        fd.is_list() => {
            let json_array: [json::RawMessage] = nil
            {
                let err = json::unmarshal(in, &json_array)
                if err != nil {
                    return (v, err)
                }
            }
            let lv = v.list()
            for raw in json_array {
                let (ve, err_1) = u.unmarshal_singular_value(lv.new_element(), raw, fd)
                if err_1 != nil {
                    return (v, err_1)
                }
                lv.append(ve)
            }
            return (v, nil)
        }
        fd.is_map() => {
            let json_object: {string: json::RawMessage} = nil
            {
                let err_2 = json::unmarshal(in, &json_object)
                if err_2 != nil {
                    return (v, err_2)
                }
            }
            let kfd = fd.map_key()
            let vfd = fd.map_value()
            let mv = v.map()
            for (key, raw_1) in json_object {
                let mutable kv: protoreflect::MapKey = protoreflect::MapKey {}
                if kfd.kind() == protoreflect::STRING_KIND {
                    kv = protoreflect::value_of(key).map_key()
                } else {
                    let (v_1, err_3) = u.unmarshal_singular_value(kfd.default(), (key as [byte]), kfd)
                    if err_3 != nil {
                        return (v_1, err_3)
                    }
                    kv = v_1.map_key()
                }
                let (vv, err_4) = u.unmarshal_singular_value(mv.new_value(), raw_1, vfd)
                if err_4 != nil {
                    return (v, err_4)
                }
                mv.set(kv, vv)
            }
            return (v, nil)
        }
        _ => {
            return u.unmarshal_singular_value(v, in, fd)
        }
    }
}

let non_finite = ({string: float}) { "\"NaN\"": math::nan(), "\"Infinity\"": math::inf(+1), "\"-Infinity\"": math::inf(-1) }

function (u: &Unmarshaler).unmarshal_singular_value(v: protoreflect::Value, in: [byte], fd: protoreflect::FieldDescriptor) -> (protoreflect::Value, Error) {
    when fd.kind() is {
        protoreflect::BOOL_KIND => {
            return unmarshal_value(in, new(boolean))
        }
        protoreflect::INT32_KIND | protoreflect::SINT32_KIND | protoreflect::SFIXED32_KIND => {
            return unmarshal_value(trim_quote(in), new(int32))
        }
        protoreflect::INT64_KIND | protoreflect::SINT64_KIND | protoreflect::SFIXED64_KIND => {
            return unmarshal_value(trim_quote(in), new(int64))
        }
        protoreflect::UINT32_KIND | protoreflect::FIXED32_KIND => {
            return unmarshal_value(trim_quote(in), new(uint32))
        }
        protoreflect::UINT64_KIND | protoreflect::FIXED64_KIND => {
            return unmarshal_value(trim_quote(in), new(uint64))
        }
        protoreflect::FLOAT_KIND => {
            {
                let (f, ok) = non_finite[(in as string)]
                if ok {
                    return (protoreflect::value_of_float32((f as float32)), nil)
                }
            }
            return unmarshal_value(trim_quote(in), new(float32))
        }
        protoreflect::DOUBLE_KIND => {
            {
                let (f_1, ok_1) = non_finite[(in as string)]
                if ok_1 {
                    return (protoreflect::value_of_float64((f_1 as float)), nil)
                }
            }
            return unmarshal_value(trim_quote(in), new(float))
        }
        protoreflect::STRING_KIND => {
            return unmarshal_value(in, new(string))
        }
        protoreflect::BYTES_KIND => {
            return unmarshal_value(in, (function() -> &[byte] { let mutable v: [byte] = nil; return &v })())
        }
        protoreflect::ENUM_KIND => {
            if has_prefix_and_suffix('"', in, '"') {
                let vd = fd.enum().values().by_name((trim_quote(in) as protoreflect::Name))
                if vd == nil {
                    return (v, fmt::errorf("unknown value %q for enum %s", in, fd.enum().full_name()))
                }
                return (protoreflect::value_of_enum(vd.number()), nil)
            }
            return unmarshal_value(in, new(protoreflect::EnumNumber))
        }
        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
            let err = u.unmarshal_message(v.message(), in)
            return (v, err)
        }
        _ => {
            panic(fmt::sprintf("invalid kind %v", fd.kind()))
        }
    }
}

function unmarshal_value(in: [byte], v: any) -> (protoreflect::Value, Error) {
    let err = json::unmarshal(in, v)
    return (protoreflect::value_of(reflect::value_of(v).elem().interface()), err)
}

function unquote_string(in: string) -> (string, Error) {
    let mutable out: string = ""
    _ = out
    let mutable err: Error = nil
    _ = err
    err = json::unmarshal((in as [byte]), &out)
    return (out, err)
}

function has_prefix_and_suffix(prefix: byte, in: [byte], suffix: byte) -> boolean {
    if (in.length() >= 2) and (in[0] == prefix) and (in[in.length() - 1] == suffix) {
        return true
    }
    return false
}

// trimQuote is like unquoteString but simply strips surrounding quotes.
// This is incorrect, but is behavior done by the legacy implementation.
function trim_quote(mutable in: [byte]) -> [byte] {
    if (in.length() >= 2) and (in[0] == '"') and (in[in.length() - 1] == '"') {
        in = in[1..<in.length() - 1]
    }
    return in
}
