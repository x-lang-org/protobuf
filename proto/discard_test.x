// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto_test

import testing
import "github.com/golang/protobuf/proto"
import "google.golang.org/protobuf/testing/protopack"
import "github.com/golang/protobuf/internal/testprotos/proto2_proto" as pb2
import "github.com/golang/protobuf/internal/testprotos/proto3_proto" as pb3

let raw_fields = protopack::Message { protopack::Tag { number: 5, type: protopack::FIXED32_TYPE }, (4041331395 as protopack::Uint32) }.marshal()

export function test_discard_unknown(t: &testing::T) {
    let tests = ([struct { desc: string, in: proto::Message, want: proto::Message }]) { struct { desc: string, in: proto::Message, want: proto::Message } { desc: "Nil", in: nil, want: nil }, struct { desc: string, in: proto::Message, want: proto::Message } { desc: "NilPtr", in: (nil as (&pb3::Message)), want: (nil as (&pb3::Message)) }, struct { desc: string, in: proto::Message, want: proto::Message } { desc: "Nested", in: &pb3::Message { name: "Aaron", nested: &pb3::Nested { cute: true, xxx_unrecognized: (raw_fields as [byte]) }, xxx_unrecognized: (raw_fields as [byte]) }, want: &pb3::Message { name: "Aaron", nested: &pb3::Nested { cute: true } } }, struct { desc: string, in: proto::Message, want: proto::Message } { desc: "Slice", in: &pb3::Message { name: "Aaron", children: ([&pb3::Message]) { &pb3::Message { name: "Sarah", xxx_unrecognized: (raw_fields as [byte]) }, &pb3::Message { name: "Abraham", xxx_unrecognized: (raw_fields as [byte]) } }, xxx_unrecognized: (raw_fields as [byte]) }, want: &pb3::Message { name: "Aaron", children: ([&pb3::Message]) { &pb3::Message { name: "Sarah" }, &pb3::Message { name: "Abraham" } } } }, struct { desc: string, in: proto::Message, want: proto::Message } { desc: "OneOf", in: &pb2::Communique { union: &pb2::Communique_Msg { msg: &pb2::Strings { string_field: proto::string_val("123"), xxx_unrecognized: (raw_fields as [byte]) } }, xxx_unrecognized: (raw_fields as [byte]) }, want: &pb2::Communique { union: &pb2::Communique_Msg { msg: &pb2::Strings { string_field: proto::string_val("123") } } } }, struct { desc: string, in: proto::Message, want: proto::Message } { desc: "Map", in: &pb2::MessageWithMap { msg_mapping: ({int64: &pb2::FloatingPoint}) { 0x4002: &pb2::FloatingPoint { exact: proto::bool_val(true), xxx_unrecognized: (raw_fields as [byte]) } } }, want: &pb2::MessageWithMap { msg_mapping: ({int64: &pb2::FloatingPoint}) { 0x4002: &pb2::FloatingPoint { exact: proto::bool_val(true) } } } }, struct { desc: string, in: proto::Message, want: proto::Message } { desc: "Extension", in: function() -> proto::Message {
        let m = &pb2::MyMessage { count: proto::int32_val(42), somegroup: &pb2::MyMessage_SomeGroup { group_field: proto::int32_val(6), xxx_unrecognized: (raw_fields as [byte]) }, xxx_unrecognized: (raw_fields as [byte]) }
        proto::set_extension(m, pb2::e_ext_more, &pb2::Ext { data: proto::string_val("extension"), xxx_unrecognized: (raw_fields as [byte]) })
        return m
    }(), want: function() -> proto::Message {
        let m_1 = &pb2::MyMessage { count: proto::int32_val(42), somegroup: &pb2::MyMessage_SomeGroup { group_field: proto::int32_val(6) } }
        proto::set_extension(m_1, pb2::e_ext_more, &pb2::Ext { data: proto::string_val("extension") })
        return m_1
    }() } }
    for tt in tests {
        proto::discard_unknown(tt.in)
        if not proto::equal(tt.in, tt.want) {
            t.errorf("test %s, expected unknown fields to be discarded\ngot  %v\nwant %v", tt.desc, tt.in, tt.want)
        }
    }
}
