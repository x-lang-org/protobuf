// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto_test

import reflect
import testing
import "github.com/golang/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "github.com/golang/protobuf/protoc-gen-go/descriptor" as descpb

export function test_registry(t: &testing::T) {
    let file = (&descpb::DescriptorProto {}).proto_reflect().descriptor().parent_file()
    let path = file.path()
    let pkg = file.package()
    {
        let got = proto::file_descriptor(path)
        if got.length() == 0 {
            t.errorf("FileDescriptor(%q) = empty, want non-empty", path)
        }
    }
    let mutable name = ((pkg + ".FieldDescriptorProto_Label") as protoreflect::FullName)
    {
        let got_1 = proto::enum_value_map((name as string))
        if got_1.length() == 0 {
            t.errorf("EnumValueMap(%q) = empty, want non-empty", name)
        }
    }
    let msg = &descpb::EnumDescriptorProto_EnumReservedRange {}
    name = msg.proto_reflect().descriptor().full_name()
    let want_type = reflect::type_of(msg)
    let got_type = proto::message_type((name as string))
    if got_type != want_type {
        t.errorf("MessageType(%q) = %v, want %v", name, got_type, want_type)
    }
}
