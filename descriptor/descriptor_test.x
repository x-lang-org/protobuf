// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module descriptor

import testing
import "github.com/google/go-cmp/cmp"
import "google.golang.org/protobuf/reflect/protoreflect"
import "github.com/golang/protobuf/protoc-gen-go/descriptor" as descpb

export function test_enum_descriptor(t: &testing::T) {
    let tests = ([struct { enum: protoreflect::Enum, idxs: [integer], name: string }]) { struct { enum: protoreflect::Enum, idxs: [integer], name: string } { enum: (0 as descpb::FieldDescriptorProto_Type), idxs: ([integer]) { (&descpb::FieldDescriptorProto {}).proto_reflect().descriptor().index(), new(descpb::FieldDescriptorProto_Type).descriptor().index() }, name: "Type" }, struct { enum: protoreflect::Enum, idxs: [integer], name: string } { enum: (0 as descpb::FieldOptions_CType), idxs: ([integer]) { (&descpb::FieldOptions {}).proto_reflect().descriptor().index(), new(descpb::FieldOptions_CType).descriptor().index() }, name: "CType" } }
    for tt in tests {
        let e = struct { export protoreflect::Enum } { Enum: tt.enum }
        let (_, idxs) = enum_raw_descriptor(e)
        {
            let diff = cmp::diff(tt.idxs, idxs)
            if diff != "" {
                t.errorf("path index mismatch (-want +got):\n%v", diff)
            }
        }
        let (_, ed) = enum_descriptor_proto(e)
        if ed.get_name() != tt.name {
            t.errorf("mismatching enum name: got %v, want %v", ed.get_name(), tt.name)
        }
    }
}

export function test_message_descriptor(t: &testing::T) {
    let tests = ([struct { message: protoreflect::ProtoMessage, idxs: [integer], name: string }]) { struct { message: protoreflect::ProtoMessage, idxs: [integer], name: string } { message: (nil as (&descpb::SourceCodeInfo_Location)), idxs: ([integer]) { (&descpb::SourceCodeInfo {}).proto_reflect().descriptor().index(), (&descpb::SourceCodeInfo_Location {}).proto_reflect().descriptor().index() }, name: "Location" }, struct { message: protoreflect::ProtoMessage, idxs: [integer], name: string } { message: (nil as (&descpb::FileDescriptorProto)), idxs: ([integer]) { (&descpb::FileDescriptorProto {}).proto_reflect().descriptor().index() }, name: "FileDescriptorProto" } }
    for tt in tests {
        let m = struct { export protoreflect::ProtoMessage } { ProtoMessage: tt.message }
        let (_, idxs) = message_raw_descriptor(m)
        {
            let diff = cmp::diff(tt.idxs, idxs)
            if diff != "" {
                t.errorf("path index mismatch (-want +got):\n%v", diff)
            }
        }
        let (_, md) = message_descriptor_proto(m)
        if md.get_name() != tt.name {
            t.errorf("mismatching message name: got %v, want %v", md.get_name(), tt.name)
        }
    }
}
