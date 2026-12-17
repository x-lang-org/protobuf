// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module ptypes

import fmt
import strings
import "github.com/golang/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"
import "github.com/golang/protobuf/ptypes/any" as anypb

const URL_PREFIX = "type.googleapis.com/"

// AnyMessageName returns the message name contained in an anypb.Any message.
// Most type assertions should use the Is function instead.
//
// Deprecated: Call the any.MessageName method instead.
export function any_message_name(any_1: &anypb::AnyType) -> (string, Error) {
    let (name, err) = any_message_name_1(any_1)
    return ((name as string), err)
}

function any_message_name_1(any_1: &anypb::AnyType) -> (protoreflect::FullName, Error) {
    if any_1 == nil {
        return ("", fmt::errorf("message is nil"))
    }
    let mutable name = (any_1.type_url as protoreflect::FullName)
    {
        let i = strings::last_index(any_1.type_url, "/")
        if i >= 0 {
            name = name[i + "/".length()..]
        }
    }
    if not name.is_valid() {
        return ("", fmt::errorf("message type url %q is invalid", any_1.type_url))
    }
    return (name, nil)
}

// MarshalAny marshals the given message m into an anypb.Any message.
//
// Deprecated: Call the anypb.New function instead.
export function marshal_any(mutable m: proto::Message) -> (&anypb::AnyType, Error) {
    when m is {
        DynamicAny as dm => {
            m = dm.Message
        }
        &DynamicAny as dm => {
            if dm == nil {
                return (nil, proto::err_nil)
            }
            m = dm.Message
        }
    }
    let (b, err) = proto::marshal(m)
    if err != nil {
        return (nil, err)
    }
    return (&anypb::AnyType { type_url: URL_PREFIX + proto::message_name(m), value: b }, nil)
}

// Empty returns a new message of the type specified in an anypb.Any message.
// It returns protoregistry.NotFound if the corresponding message type could not
// be resolved in the global registry.
//
// Deprecated: Use protoregistry.GlobalTypes.FindMessageByName instead
// to resolve the message name and create a new instance of it.
export function empty(any_1: &anypb::AnyType) -> (proto::Message, Error) {
    let (name, mutable err) = any_message_name_1(any_1)
    if err != nil {
        return (nil, err)
    }
    let (mt, _tmp) = protoregistry::global_types.find_message_by_name(name)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    return (proto::message_v1(mt.new().interface()), nil)
}

// UnmarshalAny unmarshals the encoded value contained in the anypb.Any message
// into the provided message m. It returns an error if the target message
// does not match the type in the Any message or if an unmarshal error occurs.
//
// The target message m may be a *DynamicAny message. If the underlying message
// type could not be resolved, then this returns protoregistry.NotFound.
//
// Deprecated: Call the any.UnmarshalTo method instead.
export function unmarshal_any(any_1: &anypb::AnyType, mutable m: proto::Message) -> Error {
    {
        let (mutable dm, ok) = try_as<&DynamicAny>(m)
        if ok {
            if dm.Message == nil {
                let mutable err: Error = nil
                (dm.Message, err) = empty(any_1)
                if err != nil {
                    return err
                }
            }
            m = dm.Message
        }
    }
    let (any_name, mutable err_1) = any_message_name(any_1)
    if err_1 != nil {
        return err_1
    }
    let msg_name = proto::message_name(m)
    if any_name != msg_name {
        return fmt::errorf("mismatched message type: got %q want %q", any_name, msg_name)
    }
    return proto::unmarshal(any_1.value, m)
}

// Is reports whether the Any message contains a message of the specified type.
//
// Deprecated: Call the any.MessageIs method instead.
export function is_(any_1: &anypb::AnyType, m: proto::Message) -> boolean {
    if (any_1 == nil) or (m == nil) {
        return false
    }
    let name = proto::message_name(m)
    if not strings::has_suffix(any_1.type_url, name) {
        return false
    }
    return (any_1.type_url.length() == name.length()) or (any_1.type_url[any_1.type_url.length() - name.length() - 1] == '/')
}

// DynamicAny is a value that can be passed to UnmarshalAny to automatically
// allocate a proto.Message for the type specified in an anypb.Any message.
// The allocated message is stored in the embedded proto.Message.
//
// Example:
//
//	var x ptypes.DynamicAny
//	if err := ptypes.UnmarshalAny(a, &x); err != nil { ... }
//	fmt.Printf("unmarshaled message: %v", x.Message)
//
// Deprecated: Use the any.UnmarshalNew method instead to unmarshal
// the any message contents into a new instance of the underlying message.
export struct DynamicAny {
    export proto::Message,
}

export function (m: DynamicAny).string() -> string {
    if m.Message == nil {
        return "<nil>"
    }
    return m.Message.string()
}

export function (m: DynamicAny).reset() {
    if m.Message == nil {
        return
    }
    m.Message.reset()
}

export function (m: DynamicAny).proto_message() {
    return
}

export function (m: DynamicAny).proto_reflect() -> protoreflect::Message {
    if m.Message == nil {
        return nil
    }
    return DynamicAny_1 { Message: proto::message_reflect(m.Message) }
}

struct DynamicAny_1 {
    export protoreflect::Message,
}

export function (m: DynamicAny_1).type() -> protoreflect::MessageType {
    return DynamicAnyType { MessageType: m.Message.type() }
}

export function (m: DynamicAny_1).new() -> protoreflect::Message {
    return DynamicAnyType { MessageType: m.Message.type() }.new()
}

export function (m: DynamicAny_1).interface() -> protoreflect::ProtoMessage {
    return DynamicAny { Message: proto::message_v1(m.Message.interface()) }
}

struct DynamicAnyType {
    export protoreflect::MessageType,
}

export function (t: DynamicAnyType).new() -> protoreflect::Message {
    return DynamicAny_1 { Message: t.MessageType.new() }
}

export function (t: DynamicAnyType).zero() -> protoreflect::Message {
    return DynamicAny_1 { Message: t.MessageType.zero() }
}
