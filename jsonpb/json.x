// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package jsonpb provides functionality to marshal and unmarshal between a
// protocol buffer message and JSON. It follows the specification at
// https://developers.google.com/protocol-buffers/docs/proto3#json.
//
// Do not rely on the default behavior of the standard encoding/json package
// when called on generated message types as it does not operate correctly.
//
// Deprecated: Use the "google.golang.org/protobuf/encoding/protojson"
// package instead.

module jsonpb

import "github.com/golang/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"
import "google.golang.org/protobuf/runtime/protoimpl"

// AnyResolver takes a type URL, present in an Any message,
// and resolves it into an instance of the associated message.
export interface AnyResolver {
    function resolve(type_url: string) -> (proto::Message, Error)
}

struct AnyResolver_1 {
    export AnyResolver,
}

export function (r: AnyResolver_1).find_message_by_name(message: protoreflect::FullName) -> (protoreflect::MessageType, Error) {
    return r.find_message_by_url((message as string))
}

export function (r: AnyResolver_1).find_message_by_url(url: string) -> (protoreflect::MessageType, Error) {
    let (m, err) = r.resolve(url)
    if err != nil {
        return (nil, err)
    }
    return (protoimpl::x.message_type_of(m), nil)
}

export function (r: AnyResolver_1).find_extension_by_name(field: protoreflect::FullName) -> (protoreflect::ExtensionType, Error) {
    return protoregistry::global_types.find_extension_by_name(field)
}

export function (r: AnyResolver_1).find_extension_by_number(message: protoreflect::FullName, field: protoreflect::FieldNumber) -> (protoreflect::ExtensionType, Error) {
    return protoregistry::global_types.find_extension_by_number(message, field)
}

function well_known_type(s: protoreflect::FullName) -> string {
    if s.parent() == "google.protobuf" {
        when s.name() is {
            "Empty" | "Any" | "BoolValue" | "BytesValue" | "StringValue" | "Int32Value" | "UInt32Value" | "FloatValue" | "Int64Value" | "UInt64Value" | "DoubleValue" | "Duration" | "Timestamp" | "NullValue" | "Struct" | "Value" | "ListValue" => {
                return (s.name() as string)
            }
        }
    }
    return ""
}

function is_message_set(md: protoreflect::MessageDescriptor) -> boolean {
    let (ms, ok) = try_as<interface { function is_message_set() -> boolean }>(md)
    return ok and ms.is_message_set()
}
