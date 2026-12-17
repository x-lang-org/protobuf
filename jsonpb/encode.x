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
import sort
import strconv
import strings
import time
import "github.com/golang/protobuf/proto"
import "google.golang.org/protobuf/encoding/protojson"
import "google.golang.org/protobuf/proto" as proto_v2
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"

const WRAP_JSON_MARSHAL_V2 = false

// Marshaler is a configurable object for marshaling protocol buffer messages
// to the specified JSON representation.
export struct Marshaler {
    export orig_name: boolean `json:"OrigName"`,
    export enums_as_ints: boolean `json:"EnumsAsInts"`,
    export emit_defaults: boolean `json:"EmitDefaults"`,
    export indent: string `json:"Indent"`,
    export any_resolver: AnyResolver `json:"AnyResolver"`,
}

// JSONPBMarshaler is implemented by protobuf messages that customize the
// way they are marshaled to JSON. Messages that implement this should also
// implement JSONPBUnmarshaler so that the custom format can be parsed.
//
// The JSON marshaling must follow the proto to JSON specification:
//
//	https://developers.google.com/protocol-buffers/docs/proto3#json
//
// Deprecated: Custom types should implement protobuf reflection instead.
export interface JSONPBMarshaler {
    function marshal_jsonpb(&Marshaler) -> ([byte], Error)
}

// Marshal serializes a protobuf message as JSON into w.
export function (jm: &Marshaler).marshal(w: io::Writer, m: proto::Message) -> Error {
    let (b, err) = jm.marshal_1(m)
    if b.length() > 0 {
        {
            let (_, err_1) = w.write(b)
            if err_1 != nil {
                return err_1
            }
        }
    }
    return err
}

// MarshalToString serializes a protobuf message as JSON in string form.
export function (jm: &Marshaler).marshal_to_string(m: proto::Message) -> (string, Error) {
    let (b, err) = jm.marshal_1(m)
    if err != nil {
        return ("", err)
    }
    return ((b as string), nil)
}

function (jm: &Marshaler).marshal_1(m: proto::Message) -> ([byte], Error) {
    let v = reflect::value_of(m)
    if (m == nil) or ((v.kind() == reflect::PTR) and v.is_nil()) {
        return (nil, errors::new("Marshal called with nil"))
    }
    {
        let (jsm, ok) = try_as<JSONPBMarshaler>(m)
        if ok {
            return jsm.marshal_jsonpb(jm)
        }
    }
    if WRAP_JSON_MARSHAL_V2 {
        let mutable opts = protojson::MarshalOptions { use_proto_names: jm.orig_name, use_enum_numbers: jm.enums_as_ints, emit_unpopulated: jm.emit_defaults, indent: jm.indent }
        if jm.any_resolver != nil {
            opts.resolver = AnyResolver_1 { AnyResolver: jm.any_resolver }
        }
        return opts.marshal(proto::message_reflect(m).interface())
    } else {
        let m2 = proto::message_reflect(m)
        {
            let err = proto_v2::check_initialized(m2.interface())
            if err != nil {
                return (nil, err)
            }
        }
        let w = JsonWriter { Marshaler: jm }
        let err_1 = w.marshal_message(m2, "", "")
        return (w.buf, err_1)
    }
}

struct JsonWriter {
    export &Marshaler,
    buf: [byte],
}

function (mutable w: &JsonWriter).write(s: string) {
    w.buf = w.buf.extend(s)
}

function (w: &JsonWriter).marshal_message(m: protoreflect::Message, indent: string, type_url: string) -> Error {
    {
        let (jsm, ok) = try_as<JSONPBMarshaler>(proto::message_v1(m.interface()))
        if ok {
            let (mutable b, mutable err) = jsm.marshal_jsonpb(w.Marshaler)
            if err != nil {
                return err
            }
            if type_url != "" {
                let mutable js: {string: &json::RawMessage} = nil
                {
                    err = json::unmarshal(b, &js)
                    if err != nil {
                        return fmt::errorf("type %T produced invalid JSON: %v", m.interface(), err)
                    }
                }
                let (turl, mutable err_1) = json::marshal(type_url)
                if err_1 != nil {
                    return fmt::errorf("failed to marshal type URL %q to JSON: %v", type_url, err_1)
                }
                js["@type"] = ((&turl) as (&json::RawMessage))
                {
                    (b, err_1) = json::marshal(js)
                    if err_1 != nil {
                        return err_1
                    }
                }
            }
            w.write((b as string))
            return nil
        }
    }
    let md = m.descriptor()
    let fds = md.fields()
    const SECOND_IN_NANOS = ((time::SECOND / time::NANOSECOND) as int64)
    when well_known_type(md.full_name()) is {
        "Any" => {
            return w.marshal_any(m, indent)
        }
        "BoolValue" | "BytesValue" | "StringValue" | "Int32Value" | "UInt32Value" | "FloatValue" | "Int64Value" | "UInt64Value" | "DoubleValue" => {
            let mutable fd = fds.by_number(1)
            return w.marshal_value(fd, m.get(fd), indent)
        }
        "Duration" => {
            const MAX_SECONDS_IN_DURATION = 315576000000
            let mutable s = m.get(fds.by_number(1)).int()
            let mutable ns = m.get(fds.by_number(2)).int()
            if (s < -MAX_SECONDS_IN_DURATION) or (s > MAX_SECONDS_IN_DURATION) {
                return fmt::errorf("seconds out of range %v", s)
            }
            if (ns <= -SECOND_IN_NANOS) or (ns >= SECOND_IN_NANOS) {
                return fmt::errorf("ns out of range (%v, %v)", -SECOND_IN_NANOS, SECOND_IN_NANOS)
            }
            if ((s > 0) and (ns < 0)) or ((s < 0) and (ns > 0)) {
                return errors::new("signs of seconds and nanos do not match")
            }
            let mutable sign: string = ""
            if (s < 0) or (ns < 0) {
                (sign, s, ns) = ("-", -1 * s, -1 * ns)
            }
            let mutable x = fmt::sprintf("%s%d.%09d", sign, s, ns)
            x = strings::trim_suffix(x, "000")
            x = strings::trim_suffix(x, "000")
            x = strings::trim_suffix(x, ".000")
            w.write(fmt::sprintf("\"%vs\"", x))
            return nil
        }
        "Timestamp" => {
            let mutable s_1 = m.get(fds.by_number(1)).int()
            let mutable ns_1 = m.get(fds.by_number(2)).int()
            if (ns_1 < 0) or (ns_1 >= SECOND_IN_NANOS) {
                return fmt::errorf("ns out of range [0, %v)", SECOND_IN_NANOS)
            }
            let t = time::unix(s_1, ns_1).utc()
            let mutable x_1 = t.format("2006-01-02T15:04:05.000000000")
            x_1 = strings::trim_suffix(x_1, "000")
            x_1 = strings::trim_suffix(x_1, "000")
            x_1 = strings::trim_suffix(x_1, ".000")
            w.write(fmt::sprintf("\"%vZ\"", x_1))
            return nil
        }
        "Value" => {
            let od = md.oneofs().get(0)
            let mutable fd_1 = m.which_oneof(od)
            if fd_1 == nil {
                return errors::new("nil Value")
            }
            return w.marshal_value(fd_1, m.get(fd_1), indent)
        }
        "Struct" | "ListValue" => {
            let mutable fd_2 = fds.by_number(1)
            return w.marshal_value(fd_2, m.get(fd_2), indent)
        }
    }
    w.write("{")
    if w.indent != "" {
        w.write("\n")
    }
    let mutable first_field = true
    if type_url != "" {
        {
            let mutable err_2 = w.marshal_type_url(indent, type_url)
            if err_2 != nil {
                return err_2
            }
        }
        first_field = false
    }
    {
        let mutable i = 0
        while i < fds.len() {
            let mutable fd_3 = fds.get(i)
            {
                let od_1 = fd_3.containing_oneof()
                if od_1 != nil {
                    fd_3 = m.which_oneof(od_1)
                    i += od_1.fields().len()
                    if fd_3 == nil {
                        continue
                    }
                } else {
                    i += 1
                }
            }
            let mutable v = m.get(fd_3)
            if not m.has(fd_3) {
                if not w.emit_defaults or (fd_3.containing_oneof() != nil) {
                    continue
                }
                if (fd_3.cardinality() != protoreflect::REPEATED) and ((fd_3.message() != nil) or (fd_3.syntax() == protoreflect::PROTO2)) {
                    v = protoreflect::Value {}
                }
            }
            if not first_field {
                w.write_comma()
            }
            {
                let mutable err_3 = w.marshal_field(fd_3, v, indent)
                if err_3 != nil {
                    return err_3
                }
            }
            first_field = false
        }
    }
    if md.extension_ranges().len() > 0 {
        struct Ext {
            desc: protoreflect::FieldDescriptor,
            val: protoreflect::Value,
        }
        let mutable exts: [Ext] = nil
        m.range(function(fd_4: protoreflect::FieldDescriptor, v_1: protoreflect::Value) -> boolean {
            if fd_4.is_extension() {
                exts = exts.appending(Ext { desc: fd_4, val: v_1 })
            }
            return true
        })
        sort::slice(exts, function(i_1: integer, j: integer) -> boolean {
            return exts[i_1].desc.number() < exts[j].desc.number()
        })
        for ext in exts {
            if not first_field {
                w.write_comma()
            }
            {
                let mutable err_4 = w.marshal_field(ext.desc, ext.val, indent)
                if err_4 != nil {
                    return err_4
                }
            }
            first_field = false
        }
    }
    if w.indent != "" {
        w.write("\n")
        w.write(indent)
    }
    w.write("}")
    return nil
}

function (w: &JsonWriter).write_comma() {
    if w.indent != "" {
        w.write(",\n")
    } else {
        w.write(",")
    }
}

function (w: &JsonWriter).marshal_any(m: protoreflect::Message, indent: string) -> Error {
    let md = m.descriptor()
    let type_url = m.get(md.fields().by_number(1)).string()
    let raw_val = m.get(md.fields().by_number(2)).bytes()
    let mutable m2: protoreflect::Message = nil
    if w.any_resolver != nil {
        let (mi, err) = w.any_resolver.resolve(type_url)
        if err != nil {
            return err
        }
        m2 = proto::message_reflect(mi)
    } else {
        let (mt, err_1) = protoregistry::global_types.find_message_by_url(type_url)
        if err_1 != nil {
            return err_1
        }
        m2 = mt.new()
    }
    {
        let err_2 = proto_v2::unmarshal(raw_val, m2.interface())
        if err_2 != nil {
            return err_2
        }
    }
    if well_known_type(m2.descriptor().full_name()) == "" {
        return w.marshal_message(m2, indent, type_url)
    }
    w.write("{")
    if w.indent != "" {
        w.write("\n")
    }
    {
        let err_3 = w.marshal_type_url(indent, type_url)
        if err_3 != nil {
            return err_3
        }
    }
    w.write_comma()
    if w.indent != "" {
        w.write(indent)
        w.write(w.indent)
        w.write("\"value\": ")
    } else {
        w.write("\"value\":")
    }
    {
        let err_4 = w.marshal_message(m2, indent + w.indent, "")
        if err_4 != nil {
            return err_4
        }
    }
    if w.indent != "" {
        w.write("\n")
        w.write(indent)
    }
    w.write("}")
    return nil
}

function (w: &JsonWriter).marshal_type_url(indent: string, type_url: string) -> Error {
    if w.indent != "" {
        w.write(indent)
        w.write(w.indent)
    }
    w.write("\"@type\":")
    if w.indent != "" {
        w.write(" ")
    }
    let (b, err) = json::marshal(type_url)
    if err != nil {
        return err
    }
    w.write((b as string))
    return nil
}

// marshalField writes field description and value to the Writer.
function (w: &JsonWriter).marshal_field(fd: protoreflect::FieldDescriptor, v: protoreflect::Value, indent: string) -> Error {
    if w.indent != "" {
        w.write(indent)
        w.write(w.indent)
    }
    w.write("\"")
    when {
        fd.is_extension() => {
            let mutable name = (fd.full_name() as string)
            if is_message_set(fd.containing_message()) {
                name = strings::trim_suffix(name, ".message_set_extension")
            }
            w.write("[" + name + "]")
        }
        w.orig_name => {
            let mutable name_1 = (fd.name() as string)
            if fd.kind() == protoreflect::GROUP_KIND {
                name_1 = (fd.message().name() as string)
            }
            w.write(name_1)
        }
        _ => {
            w.write((fd.json_name() as string))
        }
    }
    w.write("\":")
    if w.indent != "" {
        w.write(" ")
    }
    return w.marshal_value(fd, v, indent)
}

function (w: &JsonWriter).marshal_value(fd: protoreflect::FieldDescriptor, v: protoreflect::Value, indent: string) -> Error {
    when {
        fd.is_list() => {
            w.write("[")
            let mutable comma = ""
            let lv = v.list()
            {
                let mutable i = 0
                while i < lv.len() {
                    w.write(comma)
                    if w.indent != "" {
                        w.write("\n")
                        w.write(indent)
                        w.write(w.indent)
                        w.write(w.indent)
                    }
                    {
                        let err = w.marshal_singular_value(fd, lv.get(i), indent + w.indent)
                        if err != nil {
                            return err
                        }
                    }
                    comma = ","
                    i += 1
                }
            }
            if w.indent != "" {
                w.write("\n")
                w.write(indent)
                w.write(w.indent)
            }
            w.write("]")
            return nil
        }
        fd.is_map() => {
            let kfd = fd.map_key()
            let vfd = fd.map_value()
            let mv = v.map()
            struct Entry {
                key: protoreflect::Value,
                val: protoreflect::Value,
            }
            let mutable entries: [Entry] = nil
            mv.range(function(k: protoreflect::MapKey, v_1: protoreflect::Value) -> boolean {
                entries = entries.appending(Entry { key: k.value(), val: v_1 })
                return true
            })
            sort::slice(entries, function(i_1: integer, j: integer) -> boolean {
                when kfd.kind() is {
                    protoreflect::BOOL_KIND => {
                        return not entries[i_1].key.bool() and entries[j].key.bool()
                    }
                    protoreflect::INT32_KIND | protoreflect::SINT32_KIND | protoreflect::SFIXED32_KIND | protoreflect::INT64_KIND | protoreflect::SINT64_KIND | protoreflect::SFIXED64_KIND => {
                        return entries[i_1].key.int() < entries[j].key.int()
                    }
                    protoreflect::UINT32_KIND | protoreflect::FIXED32_KIND | protoreflect::UINT64_KIND | protoreflect::FIXED64_KIND => {
                        return entries[i_1].key.uint() < entries[j].key.uint()
                    }
                    protoreflect::STRING_KIND => {
                        return entries[i_1].key.string() < entries[j].key.string()
                    }
                    _ => {
                        panic("invalid kind")
                    }
                }
            })
            w.write("{")
            let mutable comma_1 = ""
            for entry in entries {
                w.write(comma_1)
                if w.indent != "" {
                    w.write("\n")
                    w.write(indent)
                    w.write(w.indent)
                    w.write(w.indent)
                }
                let s = fmt::sprint(entry.key.interface())
                let (b, err_1) = json::marshal(s)
                if err_1 != nil {
                    return err_1
                }
                w.write((b as string))
                w.write(":")
                if w.indent != "" {
                    w.write(" ")
                }
                {
                    let err_2 = w.marshal_singular_value(vfd, entry.val, indent + w.indent)
                    if err_2 != nil {
                        return err_2
                    }
                }
                comma_1 = ","
            }
            if w.indent != "" {
                w.write("\n")
                w.write(indent)
                w.write(w.indent)
            }
            w.write("}")
            return nil
        }
        _ => {
            return w.marshal_singular_value(fd, v, indent)
        }
    }
}

function (w: &JsonWriter).marshal_singular_value(fd: protoreflect::FieldDescriptor, v: protoreflect::Value, indent: string) -> Error {
    when {
        not v.is_valid() => {
            w.write("null")
            return nil
        }
        (fd.message() != nil) => {
            return w.marshal_message(v.message(), indent + w.indent, "")
        }
        (fd.enum() != nil) => {
            if fd.enum().full_name() == "google.protobuf.NullValue" {
                w.write("null")
                return nil
            }
            let vd = fd.enum().values().by_number(v.enum())
            if (vd == nil) or w.enums_as_ints {
                w.write(strconv::itoa((v.enum() as integer)))
            } else {
                w.write("\"" + (vd.name() as string) + "\"")
            }
            return nil
        }
        _ => {
            when v.interface() is {
                float32 | float => {
                    when {
                        math::is_inf(v.float(), +1) => {
                            w.write("\"Infinity\"")
                            return nil
                        }
                        math::is_inf(v.float(), -1) => {
                            w.write("\"-Infinity\"")
                            return nil
                        }
                        math::is_nan(v.float()) => {
                            w.write("\"NaN\"")
                            return nil
                        }
                    }
                }
                int64 | uint64 => {
                    w.write(fmt::sprintf("\"%d\"", v.interface()))
                    return nil
                }
            }
            let (b, err) = json::marshal(v.interface())
            if err != nil {
                return err
            }
            w.write((b as string))
            return nil
        }
    }
}
