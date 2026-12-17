// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto_test

import bytes
import fmt
import reflect
import sort
import strings
import sync
import testing
import "github.com/golang/protobuf/proto"
import "github.com/golang/protobuf/internal/testprotos/proto2_proto" as pb2

export function test_get_extensions_with_missing_extensions(t: &testing::T) {
    let msg = &pb2::MyMessage {}
    let ext1 = &pb2::Ext {}
    {
        let err = proto::set_extension(msg, pb2::e_ext_more, ext1)
        if err != nil {
            t.fatalf("Could not set ext1: %s", err)
        }
    }
    let (exts, err_1) = proto::get_extensions(msg, ([&proto::ExtensionDesc]) { pb2::e_ext_more, pb2::e_ext_text })
    if err_1 != nil {
        t.fatalf("GetExtensions() failed: %s", err_1)
    }
    if exts[0] != ext1 {
        t.errorf("ext1 not in returned extensions: %T %v", exts[0], exts[0])
    }
    if exts[1] != nil {
        t.errorf("ext2 in returned extensions: %T %v", exts[1], exts[1])
    }
}

export function test_get_extension_for_incomplete_desc(t: &testing::T) {
    let msg = &pb2::MyMessage { count: proto::int32_val(0) }
    let extdesc1 = &proto::ExtensionDesc { extended_type: (nil as (&pb2::MyMessage)), extension_type: (nil as (&boolean)), field: 123456789, name: "a.b", tag: "varint,123456789,opt" }
    let ext1 = proto::bool_val(true)
    {
        let err = proto::set_extension(msg, extdesc1, ext1)
        if err != nil {
            t.fatalf("Could not set ext1: %s", err)
        }
    }
    let extdesc2 = &proto::ExtensionDesc { extended_type: (nil as (&pb2::MyMessage)), extension_type: (nil as ([byte])), field: 123456790, name: "a.c", tag: "bytes,123456790,opt" }
    let ext2 = ([byte]) { 0, 1, 2, 3, 4, 5, 6, 7 }
    {
        let err_1 = proto::set_extension(msg, extdesc2, ext2)
        if err_1 != nil {
            t.fatalf("Could not set ext2: %s", err_1)
        }
    }
    let extdesc3 = &proto::ExtensionDesc { extended_type: (nil as (&pb2::MyMessage)), extension_type: (nil as (&pb2::Ext)), field: 123456791, name: "a.d", tag: "bytes,123456791,opt" }
    let ext3 = &pb2::Ext { data: proto::string_val("foo") }
    {
        let err_2 = proto::set_extension(msg, extdesc3, ext3)
        if err_2 != nil {
            t.fatalf("Could not set ext3: %s", err_2)
        }
    }
    let (b, err_3) = proto::marshal(msg)
    if err_3 != nil {
        t.fatalf("Could not marshal msg: %v", err_3)
    }
    {
        let err_4 = proto::unmarshal(b, msg)
        if err_4 != nil {
            t.fatalf("Could not unmarshal into msg: %v", err_4)
        }
    }
    let mutable expected: proto::Buffer = proto::Buffer {}
    {
        let err_5 = expected.encode_varint((((extdesc1.field << 3) | proto::WIRE_VARINT) as uint64))
        if err_5 != nil {
            t.fatalf("failed to compute expected prefix for ext1: %s", err_5)
        }
    }
    {
        let err_6 = expected.encode_varint(1)
        if err_6 != nil {
            t.fatalf("failed to compute expected value for ext1: %s", err_6)
        }
    }
    {
        let (b_1, err_7) = proto::get_extension(msg, &proto::ExtensionDesc { field: extdesc1.field })
        if err_7 != nil {
            t.fatalf("Failed to get raw value for ext1: %s", err_7)
        } else if not reflect::deep_equal(b_1, expected.bytes()) {
            t.fatalf("Raw value for ext1: got %v, want %v", b_1, expected.bytes())
        }
    }
    expected = proto::Buffer {}
    {
        let err_8 = expected.encode_varint((((extdesc2.field << 3) | proto::WIRE_BYTES) as uint64))
        if err_8 != nil {
            t.fatalf("failed to compute expected prefix for ext2: %s", err_8)
        }
    }
    {
        let err_9 = expected.encode_raw_bytes(ext2)
        if err_9 != nil {
            t.fatalf("failed to compute expected value for ext2: %s", err_9)
        }
    }
    {
        let (b_2, err_10) = proto::get_extension(msg, &proto::ExtensionDesc { field: extdesc2.field })
        if err_10 != nil {
            t.fatalf("Failed to get raw value for ext2: %s", err_10)
        } else if not reflect::deep_equal(b_2, expected.bytes()) {
            t.fatalf("Raw value for ext2: got %v, want %v", b_2, expected.bytes())
        }
    }
    expected = proto::Buffer {}
    {
        let err_11 = expected.encode_varint((((extdesc3.field << 3) | proto::WIRE_BYTES) as uint64))
        if err_11 != nil {
            t.fatalf("failed to compute expected prefix for ext3: %s", err_11)
        }
    }
    {
        let (b_3, err_12) = proto::marshal(ext3)
        if err_12 != nil {
            t.fatalf("failed to compute expected value for ext3: %s", err_12)
        } else {
            {
                let err_13 = expected.encode_raw_bytes(b_3)
                if err_13 != nil {
                    t.fatalf("failed to compute expected value for ext3: %s", err_13)
                }
            }
        }
    }
    {
        let (b_4, err_14) = proto::get_extension(msg, &proto::ExtensionDesc { field: extdesc3.field })
        if err_14 != nil {
            t.fatalf("Failed to get raw value for ext3: %s", err_14)
        } else if not reflect::deep_equal(b_4, expected.bytes()) {
            t.fatalf("Raw value for ext3: got %v, want %v", b_4, expected.bytes())
        }
    }
}

export function test_extension_descs_with_unregistered_extensions(t: &testing::T) {
    let msg = &pb2::MyMessage { count: proto::int32_val(0) }
    let extdesc1 = pb2::e_ext_more
    {
        let (descs, mutable err) = proto::extension_descs(msg)
        if (descs.length() != 0) or (err != nil) {
            t.errorf("proto.ExtensionDescs: got %d descs, error %v; want 0, nil", descs.length(), err)
        }
    }
    let ext1 = &pb2::Ext {}
    {
        let mutable err_1 = proto::set_extension(msg, extdesc1, ext1)
        if err_1 != nil {
            t.fatalf("Could not set ext1: %s", err_1)
        }
    }
    let extdesc2 = &proto::ExtensionDesc { extended_type: (nil as (&pb2::MyMessage)), extension_type: (nil as (&boolean)), field: 123456789, name: "a.b", tag: "varint,123456789,opt" }
    let ext2 = proto::bool_val(false)
    {
        let mutable err_2 = proto::set_extension(msg, extdesc2, ext2)
        if err_2 != nil {
            t.fatalf("Could not set ext2: %s", err_2)
        }
    }
    let (b, mutable err_3) = proto::marshal(msg)
    if err_3 != nil {
        t.fatalf("Could not marshal msg: %v", err_3)
    }
    {
        let mutable err_4 = proto::unmarshal(b, msg)
        if err_4 != nil {
            t.fatalf("Could not unmarshal into msg: %v", err_4)
        }
    }
    let (descs_1, _tmp) = proto::extension_descs(msg)
    err_3 = _tmp
    if err_3 != nil {
        t.fatalf("proto.ExtensionDescs: got error %v", err_3)
    }
    sort_ext_descs(descs_1)
    let want_descs = ([&proto::ExtensionDesc]) { extdesc1, &proto::ExtensionDesc { field: extdesc2.field } }
    if not reflect::deep_equal(descs_1, want_descs) {
        t.errorf("proto.ExtensionDescs(msg) sorted extension ids: got %+v, want %+v", descs_1, want_descs)
    }
}

export type ExtensionDescSlice = [&proto::ExtensionDesc]

export function (s: ExtensionDescSlice).len() -> integer {
    return s.length()
}

export function (s: ExtensionDescSlice).less(i: integer, j: integer) -> boolean {
    return s[i].field < s[j].field
}

export function (mutable s: ExtensionDescSlice).swap(i: integer, j: integer) {
    (s[i], s[j]) = (s[j], s[i])
}

function sort_ext_descs(s: [&proto::ExtensionDesc]) {
    sort::sort((s as ExtensionDescSlice))
}

export function test_get_extension_stability(t: &testing::T) {
    let check = function(m: &pb2::MyMessage) -> boolean {
        let (ext1, mutable err) = proto::get_extension(m, pb2::e_ext_more)
        if err != nil {
            t.fatalf("GetExtension() failed: %s", err)
        }
        let (ext2, _tmp) = proto::get_extension(m, pb2::e_ext_more)
        err = _tmp
        if err != nil {
            t.fatalf("GetExtension() failed: %s", err)
        }
        return ext1 == ext2
    }
    let msg = &pb2::MyMessage { count: proto::int32_val(4) }
    let ext0 = &pb2::Ext {}
    {
        let mutable err_1 = proto::set_extension(msg, pb2::e_ext_more, ext0)
        if err_1 != nil {
            t.fatalf("Could not set ext1: %s", ext0)
        }
    }
    if not check(msg) {
        t.errorf("GetExtension() not stable before marshaling")
    }
    let (bb, mutable err_2) = proto::marshal(msg)
    if err_2 != nil {
        t.fatalf("Marshal() failed: %s", err_2)
    }
    let msg1 = &pb2::MyMessage {}
    err_2 = proto::unmarshal(bb, msg1)
    if err_2 != nil {
        t.fatalf("Unmarshal() failed: %s", err_2)
    }
    if not check(msg1) {
        t.errorf("GetExtension() not stable after unmarshaling")
    }
}

export function test_get_extension_defaults(t: &testing::T) {
    let set_float64: float = 1
    let set_float32: float32 = 2
    let set_int32: int32 = 3
    let set_int64: int64 = 4
    let set_uint32: uint32 = 5
    let set_uint64: uint64 = 6
    let set_bool = true
    let set_bool2 = false
    let set_string = "Goodnight string"
    let set_bytes = ("Goodnight bytes" as [byte])
    let set_enum = pb2::DEFAULTS_MESSAGE_TWO
    struct Testcase {
        ext: &proto::ExtensionDesc,
        want: any,
        def: any,
    }
    let tests = ([Testcase]) { Testcase { ext: pb2::e_no_default_double, want: set_float64, def: nil }, Testcase { ext: pb2::e_no_default_float, want: set_float32, def: nil }, Testcase { ext: pb2::e_no_default_int32, want: set_int32, def: nil }, Testcase { ext: pb2::e_no_default_int64, want: set_int64, def: nil }, Testcase { ext: pb2::e_no_default_uint32, want: set_uint32, def: nil }, Testcase { ext: pb2::e_no_default_uint64, want: set_uint64, def: nil }, Testcase { ext: pb2::e_no_default_sint32, want: set_int32, def: nil }, Testcase { ext: pb2::e_no_default_sint64, want: set_int64, def: nil }, Testcase { ext: pb2::e_no_default_fixed32, want: set_uint32, def: nil }, Testcase { ext: pb2::e_no_default_fixed64, want: set_uint64, def: nil }, Testcase { ext: pb2::e_no_default_sfixed32, want: set_int32, def: nil }, Testcase { ext: pb2::e_no_default_sfixed64, want: set_int64, def: nil }, Testcase { ext: pb2::e_no_default_bool, want: set_bool, def: nil }, Testcase { ext: pb2::e_no_default_bool, want: set_bool2, def: nil }, Testcase { ext: pb2::e_no_default_string, want: set_string, def: nil }, Testcase { ext: pb2::e_no_default_bytes, want: set_bytes, def: nil }, Testcase { ext: pb2::e_no_default_enum, want: set_enum, def: nil }, Testcase { ext: pb2::e_default_double, want: set_float64, def: (3.1415 as float) }, Testcase { ext: pb2::e_default_float, want: set_float32, def: (3.14 as float32) }, Testcase { ext: pb2::e_default_int32, want: set_int32, def: (42 as int32) }, Testcase { ext: pb2::e_default_int64, want: set_int64, def: (43 as int64) }, Testcase { ext: pb2::e_default_uint32, want: set_uint32, def: (44 as uint32) }, Testcase { ext: pb2::e_default_uint64, want: set_uint64, def: (45 as uint64) }, Testcase { ext: pb2::e_default_sint32, want: set_int32, def: (46 as int32) }, Testcase { ext: pb2::e_default_sint64, want: set_int64, def: (47 as int64) }, Testcase { ext: pb2::e_default_fixed32, want: set_uint32, def: (48 as uint32) }, Testcase { ext: pb2::e_default_fixed64, want: set_uint64, def: (49 as uint64) }, Testcase { ext: pb2::e_default_sfixed32, want: set_int32, def: (50 as int32) }, Testcase { ext: pb2::e_default_sfixed64, want: set_int64, def: (51 as int64) }, Testcase { ext: pb2::e_default_bool, want: set_bool, def: true }, Testcase { ext: pb2::e_default_bool, want: set_bool2, def: true }, Testcase { ext: pb2::e_default_string, want: set_string, def: "Hello, string,def=foo" }, Testcase { ext: pb2::e_default_bytes, want: set_bytes, def: ("Hello, bytes" as [byte]) }, Testcase { ext: pb2::e_default_enum, want: set_enum, def: pb2::DEFAULTS_MESSAGE_ONE } }
    let check_val = function(t_1: &testing::T, name: string, test: Testcase, msg: &pb2::DefaultsMessage, val_want: any) {
        t_1.run(name, function(t_2: &testing::T) {
            let (val, err) = proto::get_extension(msg, test.ext)
            if err != nil {
                if val_want != nil {
                    t_2.errorf("GetExtension(): %s", err)
                    return
                }
                {
                    let want = proto::err_missing_extension
                    if err != want {
                        t_2.errorf("Unexpected error: got %v, want %v", err, want)
                        return
                    }
                }
                return
            }
            let ty = reflect::type_of(val)
            let ty_want = reflect::type_of(test.ext.extension_type)
            {
                let (got, want_1) = (ty, ty_want)
                if got != want_1 {
                    t_2.errorf("unexpected reflect.TypeOf(): got %v want %v", got, want_1)
                    return
                }
            }
            let tye = ty.elem()
            let tye_want = ty_want.elem()
            {
                let (got_1, want_2) = (tye, tye_want)
                if got_1 != want_2 {
                    t_2.errorf("unexpected reflect.TypeOf().Elem(): got %v want %v", got_1, want_2)
                    return
                }
            }
            {
                let (got_2, want_3) = (tye.name(), tye.name())
                if got_2 != want_3 {
                    t_2.errorf("unexpected reflect.TypeOf().Elem().Name(): got %v want %v", got_2, want_3)
                    return
                }
            }
            let mutable val_exp = val
            if ty.kind() == reflect::PTR {
                val_exp = reflect::value_of(val).elem().interface()
            }
            {
                let (got_3, want_4) = (val_exp, val_want)
                if not reflect::deep_equal(got_3, want_4) {
                    t_2.errorf("unexpected reflect.DeepEqual(): got %v want %v", got_3, want_4)
                    return
                }
            }
        })
    }
    let mutable set_to_1 = function(test_1: Testcase) -> any {
        let mutable set_to = reflect::value_of(test_1.want)
        {
            let typ = reflect::type_of(test_1.ext.extension_type)
            if typ.kind() == reflect::PTR {
                set_to = reflect::new(typ).elem()
                set_to.set(reflect::new(set_to.type().elem()))
                set_to.elem().set(reflect::value_of(test_1.want))
            }
        }
        return set_to.interface()
    }
    for test_2 in tests {
        let msg_1 = &pb2::DefaultsMessage {}
        let name_1 = test_2.ext.name
        check_val(t, name_1 + "/initial", test_2, msg_1, test_2.def)
        {
            let err_1 = proto::set_extension(msg_1, test_2.ext, set_to_1(test_2))
            if err_1 != nil {
                t.errorf("%s: SetExtension(): %v", name_1, err_1)
                continue
            }
        }
        check_val(t, name_1 + "/set", test_2, msg_1, test_2.want)
        proto::clear_extension(msg_1, test_2.ext)
        check_val(t, name_1 + "/cleared", test_2, msg_1, test_2.def)
    }
}

export function test_nil_message(t: &testing::T) {
    let name = "nil interface"
    {
        let (got, err) = proto::get_extension(nil, pb2::e_ext_more)
        if err == nil {
            t.errorf("%s: got %T %v, expected to fail", name, got, got)
        } else if not strings::contains(err.error(), "extendable") {
            t.errorf("%s: got error %v, expected not-extendable error", name, err)
        }
    }
    let nil_msg: &pb2::MyMessage = nil
    let desc = pb2::e_ext_more
    let is_not_extendable = function(err_1: Error) -> boolean {
        return strings::contains(fmt::sprint(err_1), "not an extendable")
    }
    if proto::has_extension(nil_msg, desc) {
        t.error("HasExtension(nil) = true")
    }
    {
        let (_, err_2) = proto::get_extensions(nil_msg, ([&proto::ExtensionDesc]) { desc })
        if not is_not_extendable(err_2) {
            t.errorf("GetExtensions(nil) = %q (wrong error)", err_2)
        }
    }
    {
        let (_, err_3) = proto::extension_descs(nil_msg)
        if not is_not_extendable(err_3) {
            t.errorf("ExtensionDescs(nil) = %q (wrong error)", err_3)
        }
    }
    {
        let err_4 = proto::set_extension(nil_msg, desc, nil)
        if not is_not_extendable(err_4) {
            t.errorf("SetExtension(nil) = %q (wrong error)", err_4)
        }
    }
    proto::clear_extension(nil_msg, desc)
    proto::clear_all_extensions(nil_msg)
}

export function test_extensions_round_trip(t: &testing::T) {
    let msg = &pb2::MyMessage {}
    let ext1 = &pb2::Ext { data: proto::string_val("hi") }
    let ext2 = &pb2::Ext { data: proto::string_val("there") }
    let exists = proto::has_extension(msg, pb2::e_ext_more)
    if exists {
        t.error("Extension More present unexpectedly")
    }
    {
        let mutable err = proto::set_extension(msg, pb2::e_ext_more, ext1)
        if err != nil {
            t.error(err)
        }
    }
    {
        let mutable err_1 = proto::set_extension(msg, pb2::e_ext_more, ext2)
        if err_1 != nil {
            t.error(err_1)
        }
    }
    let (e, mutable err_2) = proto::get_extension(msg, pb2::e_ext_more)
    if err_2 != nil {
        t.error(err_2)
    }
    let (x, ok) = try_as<&pb2::Ext>(e)
    if not ok {
        t.errorf("e has type %T, expected test_proto.Ext", e)
    } else if *x.data != "there" {
        t.errorf("SetExtension failed to overwrite, got %+v, not 'there'", x)
    }
    proto::clear_extension(msg, pb2::e_ext_more)
    {
        (_, err_2) = proto::get_extension(msg, pb2::e_ext_more)
        if err_2 != proto::err_missing_extension {
            t.errorf("got %v, expected ErrMissingExtension", e)
        }
    }
    {
        let mutable err_3 = proto::set_extension(msg, pb2::e_ext_more, 12)
        if err_3 == nil {
            t.error("expected some sort of type mismatch error, got nil")
        }
    }
}

export function test_nil_extension(t: &testing::T) {
    let msg = &pb2::MyMessage { count: proto::int32_val(1) }
    {
        let err = proto::set_extension(msg, pb2::e_ext_text, proto::string_val("hello"))
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err_1 = proto::set_extension(msg, pb2::e_ext_more, (nil as (&pb2::Ext)))
        if err_1 == nil {
            t.error("expected SetExtension to fail due to a nil extension")
        } else {
            {
                let want = fmt::sprintf("proto: SetExtension called with nil value of type %T", &pb2::Ext {})
                if err_1.error() != want {
                    t.errorf("expected error %v, got %v", want, err_1)
                }
            }
        }
    }
}

export function test_marshal_unmarshal_repeated_extension(t: &testing::T) {
    let tests = ([struct { name: string, ext: [&pb2::ComplexExtension] }]) { struct { name: string, ext: [&pb2::ComplexExtension] } { name: "two fields", ext: ([&pb2::ComplexExtension]) { &pb2::ComplexExtension { first: proto::int32_val(7) }, &pb2::ComplexExtension { second: proto::int32_val(11) } } }, struct { name: string, ext: [&pb2::ComplexExtension] } { name: "repeated field", ext: ([&pb2::ComplexExtension]) { &pb2::ComplexExtension { third: ([int32]) { 1000 } }, &pb2::ComplexExtension { third: ([int32]) { 2000 } } } }, struct { name: string, ext: [&pb2::ComplexExtension] } { name: "two fields and repeated field", ext: ([&pb2::ComplexExtension]) { &pb2::ComplexExtension { third: ([int32]) { 1000 } }, &pb2::ComplexExtension { first: proto::int32_val(9) }, &pb2::ComplexExtension { second: proto::int32_val(21) }, &pb2::ComplexExtension { third: ([int32]) { 2000 } } } } }
    for test in tests {
        let msg1 = &pb2::OtherMessage {}
        let mutable err = proto::set_extension(msg1, pb2::e_r_complex, test.ext)
        if err != nil {
            t.fatalf("[%s] Error setting extension: %v", test.name, err)
        }
        let (b, _tmp) = proto::marshal(msg1)
        err = _tmp
        if err != nil {
            t.fatalf("[%s] Error marshaling message: %v", test.name, err)
        }
        let msg2 = &pb2::OtherMessage {}
        err = proto::unmarshal(b, msg2)
        if err != nil {
            t.fatalf("[%s] Error unmarshaling message: %v", test.name, err)
        }
        let (e, _tmp_1) = proto::get_extension(msg2, pb2::e_r_complex)
        err = _tmp_1
        if err != nil {
            t.fatalf("[%s] Error getting extension: %v", test.name, err)
        }
        let ext = assert_as<[&pb2::ComplexExtension]>(e)
        if ext == nil {
            t.fatalf("[%s] Invalid extension", test.name)
        }
        if ext.length() != test.ext.length() {
            t.errorf("[%s] Wrong length of ComplexExtension: got: %v want: %v\n", test.name, ext.length(), test.ext.length())
        }
        for i in 0..<test.ext.length() {
            if not proto::equal(ext[i], test.ext[i]) {
                t.errorf("[%s] Wrong value for ComplexExtension[%d]: got: %v want: %v\n", test.name, i, ext[i], test.ext[i])
            }
        }
    }
}

export function test_unmarshal_repeating_non_repeated_extension(t: &testing::T) {
    let tests = ([struct { name: string, ext: [&pb2::ComplexExtension] }]) { struct { name: string, ext: [&pb2::ComplexExtension] } { name: "two fields", ext: ([&pb2::ComplexExtension]) { &pb2::ComplexExtension { first: proto::int32_val(7) }, &pb2::ComplexExtension { second: proto::int32_val(11) } } }, struct { name: string, ext: [&pb2::ComplexExtension] } { name: "repeated field", ext: ([&pb2::ComplexExtension]) { &pb2::ComplexExtension { third: ([int32]) { 1000 } }, &pb2::ComplexExtension { third: ([int32]) { 2000 } } } }, struct { name: string, ext: [&pb2::ComplexExtension] } { name: "two fields and repeated field", ext: ([&pb2::ComplexExtension]) { &pb2::ComplexExtension { third: ([int32]) { 1000 } }, &pb2::ComplexExtension { first: proto::int32_val(9) }, &pb2::ComplexExtension { second: proto::int32_val(21) }, &pb2::ComplexExtension { third: ([int32]) { 2000 } } } } }
    for test in tests {
        let buf: bytes::Buffer = bytes::Buffer {}
        let want: pb2::ComplexExtension = pb2::ComplexExtension {}
        for (i, e) in test.ext {
            proto::merge(&want, e)
            let msg = &pb2::OtherMessage {}
            let mutable err = proto::set_extension(msg, pb2::e_complex, e)
            if err != nil {
                t.fatalf("[%s] Error setting extension %d: %v", test.name, i, err)
            }
            let (b, _tmp) = proto::marshal(msg)
            err = _tmp
            if err != nil {
                t.fatalf("[%s] Error marshaling message %d: %v", test.name, i, err)
            }
            buf.write(b)
        }
        let msg2 = &pb2::OtherMessage {}
        let mutable err_1 = proto::unmarshal(buf.bytes(), msg2)
        if err_1 != nil {
            t.fatalf("[%s] Error unmarshaling message: %v", test.name, err_1)
        }
        let (e_1, _tmp_1) = proto::get_extension(msg2, pb2::e_complex)
        err_1 = _tmp_1
        if err_1 != nil {
            t.fatalf("[%s] Error getting extension: %v", test.name, err_1)
        }
        let ext = assert_as<&pb2::ComplexExtension>(e_1)
        if ext == nil {
            t.fatalf("[%s] Invalid extension", test.name)
        }
        if not proto::equal(ext, &want) {
            t.errorf("[%s] Wrong value for ComplexExtension: got: %s want: %s\n", test.name, ext, &want)
        }
    }
}

export function test_clear_all_extensions(t: &testing::T) {
    let desc = &proto::ExtensionDesc { extended_type: (nil as (&pb2::MyMessage)), extension_type: (nil as (&boolean)), field: 101010100, name: "emptyextension", tag: "varint,0,opt" }
    let m = &pb2::MyMessage {}
    if proto::has_extension(m, desc) {
        t.errorf("proto.HasExtension(%s): got true, want false", proto::marshal_text_string(m))
    }
    {
        let err = proto::set_extension(m, desc, proto::bool_val(true))
        if err != nil {
            t.errorf("proto.SetExtension(m, desc, true): got error %q, want nil", err)
        }
    }
    if not proto::has_extension(m, desc) {
        t.errorf("proto.HasExtension(%s): got false, want true", proto::marshal_text_string(m))
    }
    proto::clear_all_extensions(m)
    if proto::has_extension(m, desc) {
        t.errorf("proto.HasExtension(%s): got true, want false", proto::marshal_text_string(m))
    }
}

export function test_marshal_race(t: &testing::T) {
    let ext = &pb2::Ext {}
    let m = &pb2::MyMessage { count: proto::int32_val(4) }
    {
        let mutable err = proto::set_extension(m, pb2::e_ext_more, ext)
        if err != nil {
            t.fatalf("proto.SetExtension(m, desc, true): got error %q, want nil", err)
        }
    }
    let (b, mutable err_1) = proto::marshal(m)
    if err_1 != nil {
        t.fatalf("Could not marshal message: %v", err_1)
    }
    {
        let mutable err_2 = proto::unmarshal(b, m)
        if err_2 != nil {
            t.fatalf("Could not unmarshal message: %v", err_2)
        }
    }
    let wg = sync::WaitGroup {}
    let mutable errs = Channel<Error>::new(3)
    {
        let mutable n = 3
        while n > 0 {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                let (_, err_3) = proto::marshal(m)
                errs.send(err_3)
            }() }
            n -= 1
        }
    }
    wg.wait()
    close(errs)
    for err_4 in errs {
        err_1 = err_4
        if err_1 != nil {
            t.fatal(err_1)
        }
    }
}
