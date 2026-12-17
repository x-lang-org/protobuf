// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto_test

import testing
import "github.com/golang/protobuf/proto"
import "github.com/golang/protobuf/internal/testprotos/proto2_proto" as pb2
import "github.com/golang/protobuf/internal/testprotos/proto3_proto" as pb3

let clone_test_message = &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("Dave"), pet: ([string]) { "bunny", "kitty", "horsey" }, inner: &pb2::InnerMessage { host: proto::string_val("niles"), port: proto::int32_val(9099), connected: proto::bool_val(true) }, others: ([&pb2::OtherMessage]) { &pb2::OtherMessage { value: ("some bytes" as [byte]) } }, somegroup: &pb2::MyMessage_SomeGroup { group_field: proto::int32_val(6) }, rep_bytes: ([[byte]]) { ("sham" as [byte]), ("wow" as [byte]) } }

function init() {
    let ext = &pb2::Ext { data: proto::string_val("extension") }
    {
        let err = proto::set_extension(clone_test_message, pb2::e_ext_more, ext)
        if err != nil {
            panic("SetExtension: " + err.error())
        }
    }
    {
        let err_1 = proto::set_extension(clone_test_message, pb2::e_ext_text, proto::string_val("hello"))
        if err_1 != nil {
            panic("SetExtension: " + err_1.error())
        }
    }
    {
        let err_2 = proto::set_extension(clone_test_message, pb2::e_greeting, ([string]) { "one", "two" })
        if err_2 != nil {
            panic("SetExtension: " + err_2.error())
        }
    }
}

export function test_clone(t: &testing::T) {
    let vanilla = &pb2::MyMessage {}
    let (b, mutable err) = proto::marshal(clone_test_message)
    if err != nil {
        t.errorf("unexpected Marshal error: %v", err)
    }
    {
        let mutable err_1 = proto::unmarshal(b, vanilla)
        if err_1 != nil {
            t.errorf("unexpected Unarshal error: %v", err_1)
        }
    }
    let m = assert_as<&pb2::MyMessage>(proto::clone(clone_test_message))
    if not proto::equal(m, clone_test_message) {
        t.fatalf("Clone(%v) = %v", clone_test_message, m)
    }
    let (x1, _tmp) = proto::get_extension(m, pb2::e_ext_more)
    err = _tmp
    if err != nil {
        t.errorf("unexpected GetExtension(%v) error: %v", pb2::e_ext_more.name, err)
    }
    let (x2, _tmp_1) = proto::get_extension(m, pb2::e_ext_text)
    err = _tmp_1
    if err != nil {
        t.errorf("unexpected GetExtension(%v) error: %v", pb2::e_ext_text.name, err)
    }
    let (x3, _tmp_2) = proto::get_extension(m, pb2::e_greeting)
    err = _tmp_2
    if err != nil {
        t.errorf("unexpected GetExtension(%v) error: %v", pb2::e_greeting.name, err)
    }
    *m.inner.port += 1
    *(assert_as<&pb2::Ext>(x1)).data = "blah blah"
    *(assert_as<&string>(x2)) = "goodbye"
    assert_as<[string]>(x3)[0] = "zero"
    if not proto::equal(clone_test_message, vanilla) {
        t.fatalf("mutation on original detected:\ngot  %v\nwant %v", clone_test_message, vanilla)
    }
}

export function test_clone_nil(t: &testing::T) {
    let m: &pb2::MyMessage = nil
    {
        let c = proto::clone(m)
        if not proto::equal(m, c) {
            t.errorf("Clone(%v) = %v", m, c)
        }
    }
}

let merge_tests = ([struct { src: proto::Message, dst: proto::Message, want: proto::Message }]) { struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::MyMessage { count: proto::int32_val(42) }, dst: &pb2::MyMessage { name: proto::string_val("Dave") }, want: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("Dave") } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::MyMessage { inner: &pb2::InnerMessage { host: proto::string_val("hey"), connected: proto::bool_val(true) }, pet: ([string]) { "horsey" }, others: ([&pb2::OtherMessage]) { &pb2::OtherMessage { value: ("some bytes" as [byte]) } } }, dst: &pb2::MyMessage { inner: &pb2::InnerMessage { host: proto::string_val("niles"), port: proto::int32_val(9099) }, pet: ([string]) { "bunny", "kitty" }, others: ([&pb2::OtherMessage]) { &pb2::OtherMessage { key: proto::int64_val(31415926535) }, &pb2::OtherMessage { inner: nil } } }, want: &pb2::MyMessage { inner: &pb2::InnerMessage { host: proto::string_val("hey"), connected: proto::bool_val(true), port: proto::int32_val(9099) }, pet: ([string]) { "bunny", "kitty", "horsey" }, others: ([&pb2::OtherMessage]) { &pb2::OtherMessage { key: proto::int64_val(31415926535) }, &pb2::OtherMessage {}, &pb2::OtherMessage { value: ("some bytes" as [byte]) } } } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::MyMessage { rep_bytes: ([[byte]]) { ("wow" as [byte]) } }, dst: &pb2::MyMessage { somegroup: &pb2::MyMessage_SomeGroup { group_field: proto::int32_val(6) }, rep_bytes: ([[byte]]) { ("sham" as [byte]) } }, want: &pb2::MyMessage { somegroup: &pb2::MyMessage_SomeGroup { group_field: proto::int32_val(6) }, rep_bytes: ([[byte]]) { ("sham" as [byte]), ("wow" as [byte]) } } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::OtherMessage { value: ("foo" as [byte]) }, dst: &pb2::OtherMessage { value: ("bar" as [byte]) }, want: &pb2::OtherMessage { value: ("foo" as [byte]) } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 6: "Nigel" }, msg_mapping: ({int64: &pb2::FloatingPoint}) { 0x4001: &pb2::FloatingPoint { f: proto::float64_val(2.0) }, 0x4002: &pb2::FloatingPoint { f: proto::float64_val(2.0) } }, byte_mapping: ({boolean: [byte]}) { true: ("wowsa" as [byte]) } }, dst: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 6: "Bruce", 7: "Andrew" }, msg_mapping: ({int64: &pb2::FloatingPoint}) { 0x4002: &pb2::FloatingPoint { f: proto::float64_val(3.0), exact: proto::bool_val(true) } } }, want: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 6: "Nigel", 7: "Andrew" }, msg_mapping: ({int64: &pb2::FloatingPoint}) { 0x4001: &pb2::FloatingPoint { f: proto::float64_val(2.0) }, 0x4002: &pb2::FloatingPoint { f: proto::float64_val(2.0) } }, byte_mapping: ({boolean: [byte]}) { true: ("wowsa" as [byte]) } } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb3::Message { name: "Aaron", data: ("" as [byte]) }, dst: &pb3::Message { height_in_cm: 176, data: ("texas!" as [byte]) }, want: &pb3::Message { name: "Aaron", height_in_cm: 176, data: ("texas!" as [byte]) } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::Communique { union: &pb2::Communique_Number { number: 41 } }, dst: &pb2::Communique { union: &pb2::Communique_Name { name: "Bobby Tables" } }, want: &pb2::Communique { union: &pb2::Communique_Number { number: 41 } } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::Communique {}, dst: &pb2::Communique { union: &pb2::Communique_Name { name: "Bobby Tables" } }, want: &pb2::Communique { union: &pb2::Communique_Name { name: "Bobby Tables" } } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::Communique { union: &pb2::Communique_Number { number: 1337 } }, dst: &pb2::Communique {}, want: &pb2::Communique { union: &pb2::Communique_Number { number: 1337 } } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::Communique { union: &pb2::Communique_Col { col: pb2::MY_MESSAGE_RED } }, dst: &pb2::Communique {}, want: &pb2::Communique { union: &pb2::Communique_Col { col: pb2::MY_MESSAGE_RED } } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::Communique { union: &pb2::Communique_Data { data: ("hello" as [byte]) } }, dst: &pb2::Communique {}, want: &pb2::Communique { union: &pb2::Communique_Data { data: ("hello" as [byte]) } } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::Communique { union: &pb2::Communique_Msg { msg: &pb2::Strings { bytes_field: ([byte]) { 1, 2, 3 } } } }, dst: &pb2::Communique {}, want: &pb2::Communique { union: &pb2::Communique_Msg { msg: &pb2::Strings { bytes_field: ([byte]) { 1, 2, 3 } } } } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::Communique { union: &pb2::Communique_Msg {} }, dst: &pb2::Communique {}, want: &pb2::Communique { union: &pb2::Communique_Msg {} } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::Communique { union: &pb2::Communique_Msg { msg: &pb2::Strings { string_field: proto::string_val("123") } } }, dst: &pb2::Communique { union: &pb2::Communique_Msg { msg: &pb2::Strings { bytes_field: ([byte]) { 1, 2, 3 } } } }, want: &pb2::Communique { union: &pb2::Communique_Msg { msg: &pb2::Strings { string_field: proto::string_val("123"), bytes_field: ([byte]) { 1, 2, 3 } } } } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb3::Message { terrain: ({string: &pb3::Nested}) { "kay_a": &pb3::Nested { cute: true }, "kay_b": &pb3::Nested { bunny: "rabbit" } } }, dst: &pb3::Message { terrain: ({string: &pb3::Nested}) { "kay_a": &pb3::Nested { bunny: "lost" }, "kay_c": &pb3::Nested { bunny: "bunny" } } }, want: &pb3::Message { terrain: ({string: &pb3::Nested}) { "kay_a": &pb3::Nested { cute: true }, "kay_b": &pb3::Nested { bunny: "rabbit" }, "kay_c": &pb3::Nested { bunny: "bunny" } } } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::GoTest { f_bool_repeated: ([boolean])::with_length(0), f_int32_repeated: ([int32])::with_length(0), f_int64_repeated: ([int64])::with_length(0), f_uint32_repeated: ([uint32])::with_length(0), f_uint64_repeated: ([uint64])::with_length(0), f_float_repeated: ([float32])::with_length(0), f_double_repeated: ([float])::with_length(0), f_string_repeated: ([string])::with_length(0), f_bytes_repeated: ([[byte]])::with_length(0) }, dst: &pb2::GoTest {}, want: &pb2::GoTest { f_bool_repeated: ([boolean])::with_length(0), f_int32_repeated: ([int32])::with_length(0), f_int64_repeated: ([int64])::with_length(0), f_uint32_repeated: ([uint32])::with_length(0), f_uint64_repeated: ([uint64])::with_length(0), f_float_repeated: ([float32])::with_length(0), f_double_repeated: ([float])::with_length(0), f_string_repeated: ([string])::with_length(0), f_bytes_repeated: ([[byte]])::with_length(0) } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::GoTest {}, dst: &pb2::GoTest { f_bool_repeated: ([boolean])::with_length(0), f_int32_repeated: ([int32])::with_length(0), f_int64_repeated: ([int64])::with_length(0), f_uint32_repeated: ([uint32])::with_length(0), f_uint64_repeated: ([uint64])::with_length(0), f_float_repeated: ([float32])::with_length(0), f_double_repeated: ([float])::with_length(0), f_string_repeated: ([string])::with_length(0), f_bytes_repeated: ([[byte]])::with_length(0) }, want: &pb2::GoTest { f_bool_repeated: ([boolean])::with_length(0), f_int32_repeated: ([int32])::with_length(0), f_int64_repeated: ([int64])::with_length(0), f_uint32_repeated: ([uint32])::with_length(0), f_uint64_repeated: ([uint64])::with_length(0), f_float_repeated: ([float32])::with_length(0), f_double_repeated: ([float])::with_length(0), f_string_repeated: ([string])::with_length(0), f_bytes_repeated: ([[byte]])::with_length(0) } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::GoTest { f_bytes_repeated: ([[byte]]) { nil, ([byte])::with_length(0), ([byte]) { 0 } } }, dst: &pb2::GoTest {}, want: &pb2::GoTest { f_bytes_repeated: ([[byte]]) { nil, ([byte])::with_length(0), ([byte]) { 0 } } } }, struct { src: proto::Message, dst: proto::Message, want: proto::Message } { src: &pb2::MyMessage { others: ([&pb2::OtherMessage])::with_length(0) }, dst: &pb2::MyMessage {}, want: &pb2::MyMessage { others: ([&pb2::OtherMessage])::with_length(0) } } }

export function test_merge(t: &testing::T) {
    for m in merge_tests {
        let got = proto::clone(m.dst)
        if not proto::equal(got, m.dst) {
            t.errorf("Clone()\ngot  %v\nwant %v", got, m.dst)
            continue
        }
        proto::merge(got, m.src)
        if not proto::equal(got, m.want) {
            t.errorf("Merge(%v, %v)\ngot  %v\nwant %v", m.dst, m.src, got, m.want)
        }
    }
}
