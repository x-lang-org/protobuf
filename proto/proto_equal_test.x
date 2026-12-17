// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto_test

import testing
import "github.com/golang/protobuf/proto"
import "github.com/golang/protobuf/internal/testprotos/proto2_proto" as pb2
import "github.com/golang/protobuf/internal/testprotos/proto3_proto" as pb3

// Four identical base messages.
// The init function adds extensions to some of them.
let message_without_extension = &pb2::MyMessage { count: proto::int32_val(7) }

let message_with_extension1a = &pb2::MyMessage { count: proto::int32_val(7) }

let message_with_extension1b = &pb2::MyMessage { count: proto::int32_val(7) }

let message_with_extension2 = &pb2::MyMessage { count: proto::int32_val(7) }

let message_with_extension3a = &pb2::MyMessage { count: proto::int32_val(7) }

let message_with_extension3b = &pb2::MyMessage { count: proto::int32_val(7) }

let message_with_extension3c = &pb2::MyMessage { count: proto::int32_val(7) }

// Two messages with non-message extensions.
let message_with_int32_extension1 = &pb2::MyMessage { count: proto::int32_val(8) }

let message_with_int32_extension2 = &pb2::MyMessage { count: proto::int32_val(8) }

function init() {
    let ext1 = &pb2::Ext { data: proto::string_val("Kirk") }
    let ext2 = &pb2::Ext { data: proto::string_val("Picard") }
    {
        let err = proto::set_extension(message_with_extension1a, pb2::e_ext_more, ext1)
        if err != nil {
            panic("proto.SetExtension on 1a failed: " + err.error())
        }
    }
    {
        let err_1 = proto::set_extension(message_with_extension1b, pb2::e_ext_more, ext1)
        if err_1 != nil {
            panic("proto.SetExtension on 1b failed: " + err_1.error())
        }
    }
    let (buf, err_2) = proto::marshal(message_with_extension1b)
    if err_2 != nil {
        panic("proto.Marshal of 1b failed: " + err_2.error())
    }
    message_with_extension1b.reset()
    {
        let err_3 = proto::unmarshal(buf, message_with_extension1b)
        if err_3 != nil {
            panic("proto.Unmarshal of 1b failed: " + err_3.error())
        }
    }
    {
        let err_4 = proto::set_extension(message_with_extension2, pb2::e_ext_more, ext2)
        if err_4 != nil {
            panic("proto.SetExtension on 2 failed: " + err_4.error())
        }
    }
    {
        let err_5 = proto::set_extension(message_with_int32_extension1, pb2::e_ext_number, proto::int32_val(23))
        if err_5 != nil {
            panic("proto.SetExtension on Int32-1 failed: " + err_5.error())
        }
    }
    {
        let err_6 = proto::set_extension(message_with_int32_extension1, pb2::e_ext_number, proto::int32_val(24))
        if err_6 != nil {
            panic("proto.SetExtension on Int32-2 failed: " + err_6.error())
        }
    }
    if proto::registered_extensions(message_with_extension3a)[200] != nil {
        panic("expect extension 200 unregistered")
    }
    let bytes = ([byte]) { 0xc0, 0x0c, 0x01 }
    let bytes2 = ([byte]) { 0xc0, 0x0c, 0x02 }
    proto::set_raw_extension(message_with_extension3a, 200, bytes)
    proto::set_raw_extension(message_with_extension3b, 200, bytes)
    proto::set_raw_extension(message_with_extension3c, 200, bytes2)
}

export let equal_tests = ([struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean }]) { struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "different types", a: &pb2::GoEnum {}, b: &pb2::GoTestField {}, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "equal empty", a: &pb2::GoEnum {}, b: &pb2::GoEnum {}, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "nil vs nil", a: nil, b: nil, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "typed nil vs typed nil", a: (nil as (&pb2::GoEnum)), b: (nil as (&pb2::GoEnum)), exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "typed nil vs empty", a: (nil as (&pb2::GoEnum)), b: &pb2::GoEnum {}, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "different typed nil", a: (nil as (&pb2::GoEnum)), b: (nil as (&pb2::GoTestField)), exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "one set field, one unset field", a: &pb2::GoTestField { label: proto::string_val("foo") }, b: &pb2::GoTestField {}, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "one set field zero, one unset field", a: &pb2::GoTest { param: proto::int32_val(0) }, b: &pb2::GoTest {}, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "different set fields", a: &pb2::GoTestField { label: proto::string_val("foo") }, b: &pb2::GoTestField { label: proto::string_val("bar") }, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "equal set", a: &pb2::GoTestField { label: proto::string_val("foo") }, b: &pb2::GoTestField { label: proto::string_val("foo") }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "repeated, one set", a: &pb2::GoTest { f_int32_repeated: ([int32]) { 2, 3 } }, b: &pb2::GoTest {}, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "repeated, different length", a: &pb2::GoTest { f_int32_repeated: ([int32]) { 2, 3 } }, b: &pb2::GoTest { f_int32_repeated: ([int32]) { 2 } }, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "repeated, different value", a: &pb2::GoTest { f_int32_repeated: ([int32]) { 2 } }, b: &pb2::GoTest { f_int32_repeated: ([int32]) { 3 } }, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "repeated, equal", a: &pb2::GoTest { f_int32_repeated: ([int32]) { 2, 4 } }, b: &pb2::GoTest { f_int32_repeated: ([int32]) { 2, 4 } }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "repeated, nil equal nil", a: &pb2::GoTest { f_int32_repeated: nil }, b: &pb2::GoTest { f_int32_repeated: nil }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "repeated, nil equal empty", a: &pb2::GoTest { f_int32_repeated: nil }, b: &pb2::GoTest { f_int32_repeated: ([int32])::with_length(0) }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "repeated, empty equal nil", a: &pb2::GoTest { f_int32_repeated: ([int32])::with_length(0) }, b: &pb2::GoTest { f_int32_repeated: nil }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "nested, different", a: &pb2::GoTest { required_field: &pb2::GoTestField { label: proto::string_val("foo") } }, b: &pb2::GoTest { required_field: &pb2::GoTestField { label: proto::string_val("bar") } }, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "nested, equal", a: &pb2::GoTest { required_field: &pb2::GoTestField { label: proto::string_val("wow") } }, b: &pb2::GoTest { required_field: &pb2::GoTestField { label: proto::string_val("wow") } }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "bytes", a: &pb2::OtherMessage { value: ("foo" as [byte]) }, b: &pb2::OtherMessage { value: ("foo" as [byte]) }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "bytes, empty", a: &pb2::OtherMessage { value: ([byte])::with_length(0) }, b: &pb2::OtherMessage { value: ([byte])::with_length(0) }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "bytes, empty vs nil", a: &pb2::OtherMessage { value: ([byte])::with_length(0) }, b: &pb2::OtherMessage { value: nil }, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "repeated bytes", a: &pb2::MyMessage { rep_bytes: ([[byte]]) { ("sham" as [byte]), ("wow" as [byte]) } }, b: &pb2::MyMessage { rep_bytes: ([[byte]]) { ("sham" as [byte]), ("wow" as [byte]) } }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "proto3 bytes, empty vs nil", a: &pb3::Message { data: ([byte])::with_length(0) }, b: &pb3::Message { data: nil }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "extension vs. no extension", a: message_without_extension, b: message_with_extension1a, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "extension vs. same extension", a: message_with_extension1a, b: message_with_extension1b, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "extension vs. different extension", a: message_with_extension1a, b: message_with_extension2, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "int32 extension vs. itself", a: message_with_int32_extension1, b: message_with_int32_extension1, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "int32 extension vs. a different int32", a: message_with_int32_extension1, b: message_with_int32_extension2, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "unregistered extension same", a: message_with_extension3a, b: message_with_extension3b, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "unregistered extension different", a: message_with_extension3a, b: message_with_extension3c, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "message with group", a: &pb2::MyMessage { count: proto::int32_val(1), somegroup: &pb2::MyMessage_SomeGroup { group_field: proto::int32_val(5) } }, b: &pb2::MyMessage { count: proto::int32_val(1), somegroup: &pb2::MyMessage_SomeGroup { group_field: proto::int32_val(5) } }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "map same", a: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 1: "Ken" } }, b: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 1: "Ken" } }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "map different entry", a: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 1: "Ken" } }, b: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 2: "Rob" } }, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "map different key only", a: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 1: "Ken" } }, b: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 2: "Ken" } }, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "map different value only", a: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 1: "Ken" } }, b: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 1: "Rob" } }, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "zero-length maps same", a: &pb2::MessageWithMap { name_mapping: ({int32: string})::new() }, b: &pb2::MessageWithMap { name_mapping: nil }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "orders in map don't matter", a: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 1: "Ken", 2: "Rob" } }, b: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 2: "Rob", 1: "Ken" } }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "oneof same", a: &pb2::Communique { union: &pb2::Communique_Number { number: 41 } }, b: &pb2::Communique { union: &pb2::Communique_Number { number: 41 } }, exp: true }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "oneof one nil", a: &pb2::Communique { union: &pb2::Communique_Number { number: 41 } }, b: &pb2::Communique {}, exp: false }, struct { desc: string, a: proto::Message, b: proto::Message, exp: boolean } { desc: "oneof different", a: &pb2::Communique { union: &pb2::Communique_Number { number: 41 } }, b: &pb2::Communique { union: &pb2::Communique_Name { name: "Bobby Tables" } }, exp: false } }

export function test_equal(t: &testing::T) {
    for tc in equal_tests {
        {
            let res = proto::equal(tc.a, tc.b)
            if res != tc.exp {
                t.errorf("%v: Equal(%v, %v) = %v, want %v", tc.desc, tc.a, tc.b, res, tc.exp)
            }
        }
    }
}
