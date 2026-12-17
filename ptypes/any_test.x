// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module ptypes

import reflect
import testing
import "github.com/golang/protobuf/proto"
import "github.com/golang/protobuf/protoc-gen-go/descriptor" as descriptorpb
import "github.com/golang/protobuf/ptypes/any" as anypb

export function test_marshal_unmarshal(t: &testing::T) {
    let orig = &anypb::AnyType { value: ("test" as [byte]) }
    let (packed, mutable err) = marshal_any(orig)
    if err != nil {
        t.errorf("MarshalAny(%+v): got: _, %v exp: _, nil", orig, err)
    }
    let unpacked = &anypb::AnyType {}
    err = unmarshal_any(packed, unpacked)
    if (err != nil) or not proto::equal(unpacked, orig) {
        t.errorf("got: %v, %+v; want nil, %+v", err, unpacked, orig)
    }
}

export function test_is(t: &testing::T) {
    let (a, err) = marshal_any(&descriptorpb::FileDescriptorProto {})
    if err != nil {
        t.fatal(err)
    }
    if is_(a, &descriptorpb::DescriptorProto {}) {
        t.error("FileDescriptorProto is not a DescriptorProto, but Is says it is")
    }
    if is_(a, &descriptorpb::EnumDescriptorProto {}) {
        t.error("FileDescriptorProto is not an EnumDescriptorProto, but Is says it is")
    }
    if not is_(a, &descriptorpb::FileDescriptorProto {}) {
        t.error("FileDescriptorProto is indeed a FileDescriptorProto, but Is says it is not")
    }
}

export function test_is_different_url_prefixes(t: &testing::T) {
    let m = &descriptorpb::FileDescriptorProto {}
    let a = &anypb::AnyType { type_url: "foo/bar/" + proto::message_name(m) }
    if not is_(a, m) {
        t.errorf("message with type url %q didn't satisfy Is for type %q", a.type_url, proto::message_name(m))
    }
}

export function test_is_corner_cases(t: &testing::T) {
    let m = &descriptorpb::FileDescriptorProto {}
    if is_(nil, m) {
        t.errorf("message with nil type url incorrectly claimed to be %q", proto::message_name(m))
    }
    let no_prefix = &anypb::AnyType { type_url: proto::message_name(m) }
    if not is_(no_prefix, m) {
        t.errorf("message with type url %q didn't satisfy Is for type %q", no_prefix.type_url, proto::message_name(m))
    }
    let short_prefix = &anypb::AnyType { type_url: "/" + proto::message_name(m) }
    if not is_(short_prefix, m) {
        t.errorf("message with type url %q didn't satisfy Is for type %q", short_prefix.type_url, proto::message_name(m))
    }
}

export function test_unmarshal_dynamic(t: &testing::T) {
    let want = &descriptorpb::FileDescriptorProto { name: proto::string_val("foo") }
    let (a, err) = marshal_any(want)
    if err != nil {
        t.fatal(err)
    }
    let got: DynamicAny = DynamicAny {}
    {
        let err_1 = unmarshal_any(a, &got)
        if err_1 != nil {
            t.fatal(err_1)
        }
    }
    if not proto::equal(got.Message, want) {
        t.errorf("invalid result from UnmarshalAny, got %q want %q", got.Message, want)
    }
}

export function test_empty(t: &testing::T) {
    let want = &descriptorpb::FileDescriptorProto {}
    let (mutable a, mutable err) = marshal_any(want)
    if err != nil {
        t.fatal(err)
    }
    let (got, _tmp) = empty(a)
    err = _tmp
    if err != nil {
        t.fatal(err)
    }
    if not proto::equal(got, want) {
        t.errorf("unequal empty message, got %q, want %q", got, want)
    }
    a.type_url = "type.googleapis.com/google.protobuf.FieldMask"
    {
        let (_, mutable err_1) = empty(a)
        if err_1 == nil {
            t.errorf("got no error for an attempt to create a message of type %q, which shouldn't be linked in", a.type_url)
        }
    }
}

export function test_empty_corner_cases(t: &testing::T) {
    let (_, mutable err) = empty(nil)
    if err == nil {
        t.error("expected Empty for nil to fail")
    }
    let want = &descriptorpb::FileDescriptorProto {}
    let no_prefix = &anypb::AnyType { type_url: proto::message_name(want) }
    let (mutable got, _tmp) = empty(no_prefix)
    err = _tmp
    if err != nil {
        t.errorf("Empty for any type %q failed: %s", no_prefix.type_url, err)
    }
    if not proto::equal(got, want) {
        t.errorf("Empty for any type %q differs, got %q, want %q", no_prefix.type_url, got, want)
    }
    let short_prefix = &anypb::AnyType { type_url: "/" + proto::message_name(want) }
    (got, err) = empty(short_prefix)
    if err != nil {
        t.errorf("Empty for any type %q failed: %s", short_prefix.type_url, err)
    }
    if not proto::equal(got, want) {
        t.errorf("Empty for any type %q differs, got %q, want %q", short_prefix.type_url, got, want)
    }
}

export function test_any_reflect(t: &testing::T) {
    let want = &descriptorpb::FileDescriptorProto { name: proto::string_val("foo") }
    let (a, err) = marshal_any(want)
    if err != nil {
        t.fatal(err)
    }
    let got: DynamicAny = DynamicAny {}
    {
        let err_1 = unmarshal_any(a, &got)
        if err_1 != nil {
            t.fatal(err_1)
        }
    }
    let want_name = want.proto_reflect().descriptor().full_name()
    let got_name = got.proto_reflect().descriptor().full_name()
    if got_name != want_name {
        t.errorf("name mismatch: got %v, want %v", got_name, want_name)
    }
    let want_type = reflect::type_of(got)
    let mutable got_type = reflect::type_of(got.proto_reflect().interface())
    if got_type != want_type {
        t.errorf("ProtoReflect().Interface() round-trip type mismatch: got %v, want %v", got_type, want_type)
    }
    got_type = reflect::type_of(got.proto_reflect().new().interface())
    if got_type != want_type {
        t.errorf("ProtoReflect().New().Interface() type mismatch: got %v, want %v", got_type, want_type)
    }
    got_type = reflect::type_of(got.proto_reflect().type().new().interface())
    if got_type != want_type {
        t.errorf("ProtoReflect().Type().New().Interface() type mismatch: got %v, want %v", got_type, want_type)
    }
    got_type = reflect::type_of(got.proto_reflect().type().zero().interface())
    if got_type != want_type {
        t.errorf("ProtoReflect().Type().Zero().Interface() type mismatch: got %v, want %v", got_type, want_type)
    }
}
