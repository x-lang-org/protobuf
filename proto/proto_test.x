// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto_test

import bytes
import encoding.json
import errors
import fmt
import log
import math
import math.rand
import reflect
import runtime.debug
import strings
import sync
import testing
import time
import "github.com/golang/protobuf/proto"
import "google.golang.org/protobuf/testing/protopack"
import "github.com/golang/protobuf/internal/testprotos/proto2_proto" as pb2
import "github.com/golang/protobuf/internal/testprotos/proto3_proto" as pb3
import "github.com/golang/protobuf/ptypes/timestamp" as tspb

function init_go_test_field() -> &pb2::GoTestField {
    let mutable f = &pb2::GoTestField {}
    f.label = proto::string_val("label")
    f.type = proto::string_val("type")
    return f
}

// These are all structurally equivalent but the tag numbers differ.
// (It's remarkable that required, optional, and repeated all have
// 8 letters.)
function init_go_test_required_group() -> &pb2::GoTest_RequiredGroup {
    return &pb2::GoTest_RequiredGroup { required_field: proto::string_val("required") }
}

function init_go_test_optional_group() -> &pb2::GoTest_OptionalGroup {
    return &pb2::GoTest_OptionalGroup { required_field: proto::string_val("optional") }
}

function init_go_test_repeated_group() -> &pb2::GoTest_RepeatedGroup {
    return &pb2::GoTest_RepeatedGroup { required_field: proto::string_val("repeated") }
}

function init_go_test(setdefaults: boolean) -> &pb2::GoTest {
    let mutable pb = &pb2::GoTest {}
    if setdefaults {
        pb.f_bool_defaulted = proto::bool_val(pb2::DEFAULT_GO_TEST_F_BOOL_DEFAULTED)
        pb.f_int32_defaulted = proto::int32_val(pb2::DEFAULT_GO_TEST_F_INT32_DEFAULTED)
        pb.f_int64_defaulted = proto::int64_val(pb2::DEFAULT_GO_TEST_F_INT64_DEFAULTED)
        pb.f_fixed32_defaulted = proto::uint32_val(pb2::DEFAULT_GO_TEST_F_FIXED32_DEFAULTED)
        pb.f_fixed64_defaulted = proto::uint64_val(pb2::DEFAULT_GO_TEST_F_FIXED64_DEFAULTED)
        pb.f_uint32_defaulted = proto::uint32_val(pb2::DEFAULT_GO_TEST_F_UINT32_DEFAULTED)
        pb.f_uint64_defaulted = proto::uint64_val(pb2::DEFAULT_GO_TEST_F_UINT64_DEFAULTED)
        pb.f_float_defaulted = proto::float32_val(pb2::DEFAULT_GO_TEST_F_FLOAT_DEFAULTED)
        pb.f_double_defaulted = proto::float64_val(pb2::DEFAULT_GO_TEST_F_DOUBLE_DEFAULTED)
        pb.f_string_defaulted = proto::string_val(pb2::DEFAULT_GO_TEST_F_STRING_DEFAULTED)
        pb.f_bytes_defaulted = pb2::default_go_test_f_bytes_defaulted
        pb.f_sint32_defaulted = proto::int32_val(pb2::DEFAULT_GO_TEST_F_SINT32_DEFAULTED)
        pb.f_sint64_defaulted = proto::int64_val(pb2::DEFAULT_GO_TEST_F_SINT64_DEFAULTED)
        pb.f_sfixed32_defaulted = proto::int32_val(pb2::DEFAULT_GO_TEST_F_SFIXED32_DEFAULTED)
        pb.f_sfixed64_defaulted = proto::int64_val(pb2::DEFAULT_GO_TEST_F_SFIXED64_DEFAULTED)
    }
    pb.kind = pb2::GO_TEST_TIME.enum()
    pb.required_field = init_go_test_field()
    pb.f_bool_required = proto::bool_val(true)
    pb.f_int32_required = proto::int32_val(3)
    pb.f_int64_required = proto::int64_val(6)
    pb.f_fixed32_required = proto::uint32_val(32)
    pb.f_fixed64_required = proto::uint64_val(64)
    pb.f_uint32_required = proto::uint32_val(3232)
    pb.f_uint64_required = proto::uint64_val(6464)
    pb.f_float_required = proto::float32_val(3232)
    pb.f_double_required = proto::float64_val(6464)
    pb.f_string_required = proto::string_val("string")
    pb.f_bytes_required = ("bytes" as [byte])
    pb.f_sint32_required = proto::int32_val(-32)
    pb.f_sint64_required = proto::int64_val(-64)
    pb.f_sfixed32_required = proto::int32_val(-32)
    pb.f_sfixed64_required = proto::int64_val(-64)
    pb.requiredgroup = init_go_test_required_group()
    return pb
}

function overify(t: &testing::T, pb: &pb2::GoTest, want: [byte]) {
    let bb = &proto::Buffer {}
    let mutable err = bb.marshal(pb)
    let mutable got = bb.bytes()
    if err != nil {
        t.logf("overify marshal-1 err = %v", err)
    }
    if not bytes::equal(got, want) {
        t.fatalf("got %q\nwant  %q", got, want)
    }
    let pbd = &pb2::GoTest {}
    err = bb.unmarshal(pbd)
    if err != nil {
        t.fatalf("overify unmarshal err = %v", err)
    }
    bb.reset()
    err = bb.marshal(pbd)
    got = bb.bytes()
    if err != nil {
        t.fatalf("overify marshal-2 err = %v", err)
    }
    if not bytes::equal(got, want) {
        t.fatalf("got %q\nwant  %q", got, want)
    }
}

// When hooks are enabled, RequiredNotSetError is typed alias to internal/proto
// package. Binary serialization has not been wrapped yet and hence produces
// requiredNotSetError instead. This function is a work-around to identify both
// aliased and non-aliased types.
function is_required_not_set_error(err: Error) -> boolean {
    let (e, ok) = try_as<interface { function required_not_set() -> boolean }>(err)
    return ok and e.required_not_set()
}

// Simple tests for numeric encode/decode primitives (varint, etc.)
export function test_numeric_primitives(t: &testing::T) {
    {
        let mutable i = (0 as uint64)
        while i < 1e6 {
            let o = &proto::Buffer {}
            if o.encode_varint(i) != nil {
                t.error("EncodeVarint")
                break
            }
            let (mutable x, mutable e) = o.decode_varint()
            if e != nil {
                t.fatal("DecodeVarint")
            }
            if x != i {
                t.fatal("varint decode fail:", i, x)
            }
            o.reset()
            if o.encode_fixed32(i) != nil {
                t.fatal("encFixed32")
            }
            (x, e) = o.decode_fixed32()
            if e != nil {
                t.fatal("decFixed32")
            }
            if x != i {
                t.fatal("fixed32 decode fail:", i, x)
            }
            o.reset()
            if o.encode_fixed64(i * 1234567) != nil {
                t.error("encFixed64")
                break
            }
            (x, e) = o.decode_fixed64()
            if e != nil {
                t.error("decFixed64")
                break
            }
            if x != (i * 1234567) {
                t.error("fixed64 decode fail:", i * 1234567, x)
                break
            }
            o.reset()
            let i32 = ((i - 12345) as int32)
            if o.encode_zigzag32((i32 as uint64)) != nil {
                t.fatal("EncodeZigzag32")
            }
            (x, e) = o.decode_zigzag32()
            if e != nil {
                t.fatal("DecodeZigzag32")
            }
            if x != ((i32 as uint32) as uint64) {
                t.fatal("zigzag32 decode fail:", i32, x)
            }
            o.reset()
            let i64 = ((i - 12345) as int64)
            if o.encode_zigzag64((i64 as uint64)) != nil {
                t.fatal("EncodeZigzag64")
            }
            (x, e) = o.decode_zigzag64()
            if e != nil {
                t.fatal("DecodeZigzag64")
            }
            if x != (i64 as uint64) {
                t.fatal("zigzag64 decode fail:", i64, x)
            }
            i += 111
        }
    }
}

// fakeMarshaler is a simple struct implementing Marshaler and Message interfaces.
struct FakeMarshaler {
    b: [byte],
    err: Error,
}

export function (f: &FakeMarshaler).marshal() -> ([byte], Error) {
    return (f.b, f.err)
}

export function (f: &FakeMarshaler).string() -> string {
    return fmt::sprintf("Bytes: %v Error: %v", f.b, f.err)
}

export function (f: &FakeMarshaler).proto_message() {
}

export function (f: &FakeMarshaler).reset() {
}

struct MsgWithFakeMarshaler {
    export m: &FakeMarshaler `protobuf:"bytes,1,opt,name=fake" json:"M"`,
}

export function (m: &MsgWithFakeMarshaler).string() -> string {
    return proto::compact_text_string(m)
}

export function (m: &MsgWithFakeMarshaler).proto_message() {
}

export function (m: &MsgWithFakeMarshaler).reset() {
}

// Simple tests for proto messages that implement the Marshaler interface.
export function test_marshaler_encoding(t: &testing::T) {
    let tests = ([struct { name: string, m: proto::Message, want: [byte], err_type: reflect::Type }]) { struct { name: string, m: proto::Message, want: [byte], err_type: reflect::Type } { name: "Marshaler that fails", m: &FakeMarshaler { err: errors::new("some marshal err"), b: ([byte]) { 5, 6, 7 } }, err_type: reflect::type_of(errors::new("some marshal err")) }, struct { name: string, m: proto::Message, want: [byte], err_type: reflect::Type } { name: "Marshaler that fails with RequiredNotSetError", m: &MsgWithFakeMarshaler { m: &FakeMarshaler { err: &proto::RequiredNotSetError {}, b: ([byte]) { 5, 6, 7 } } }, err_type: reflect::type_of(&proto::RequiredNotSetError {}) }, struct { name: string, m: proto::Message, want: [byte], err_type: reflect::Type } { name: "Marshaler that succeeds", m: &FakeMarshaler { b: ([byte]) { 0, 1, 2, 3, 4, 127, 255 } }, want: ([byte]) { 0, 1, 2, 3, 4, 127, 255 } } }
    for test in tests {
        t.run(test.name, function(t_1: &testing::T) {
            let b = proto::new_buffer(nil)
            let err = b.marshal(test.m)
            if reflect::type_of(err) != test.err_type {
                t_1.errorf("got err %T(%v) wanted %T", err, err, test.err_type)
            }
            if err != nil {
                return
            }
            if not reflect::deep_equal(test.want, b.bytes()) {
                t_1.errorf("got bytes %v wanted %v", b.bytes(), test.want)
            }
            {
                let size = proto::size(test.m)
                if size != b.bytes().length() {
                    t_1.errorf("Size(_) = %v, but marshaled to %v bytes", size, b.bytes().length())
                }
            }
            let (m, m_err) = proto::marshal(test.m)
            if not bytes::equal(b.bytes(), m) {
                t_1.errorf("Marshal returned %v, but (*Buffer).Marshal wrote %v", m, b.bytes())
            }
            if not reflect::deep_equal(err, m_err) {
                t_1.errorf("Marshal err = %v, but (*Buffer).Marshal returned %v", m_err, err)
            }
        })
    }
}

// Ensure that Buffer.Marshal uses O(N) memory for N messages
export function test_buffer_marshal_allocs(t: &testing::T) {
    let value = &pb2::OtherMessage { key: proto::int64_val(1) }
    let msg = &pb2::MyMessage { count: proto::int32_val(1), others: ([&pb2::OtherMessage]) { value } }
    for prealloc in ([integer]) { 0, 100, 10000 } {
        const COUNT = 1000
        let b: proto::Buffer = proto::Buffer {}
        let s = ([byte])::with_capacity(proto::size(msg))
        let marshal_allocs = testing::allocs_per_run(COUNT, function() {
            b.set_buf(s)
            let err = b.marshal(msg)
            if err != nil {
                t.errorf("Marshal err = %q", err)
            }
        })
        b.set_buf(([byte])::with_capacity(prealloc))
        let buffer_allocs = testing::allocs_per_run(COUNT, function() {
            let err_1 = b.marshal(msg)
            if err_1 != nil {
                t.errorf("Marshal err = %q", err_1)
            }
        })
        if marshal_allocs != buffer_allocs {
            t.errorf("%v allocs/op when writing to a preallocated buffer", marshal_allocs)
            t.errorf("%v allocs/op when repeatedly appending to a buffer", buffer_allocs)
            t.errorf("expect amortized allocs/op to be identical")
        }
    }
}

// Simple tests for bytes
export function test_bytes_primitives(t: &testing::T) {
    let bb = &proto::Buffer {}
    let want = ("now is the time" as [byte])
    {
        let err = bb.encode_raw_bytes(want)
        if err != nil {
            t.errorf("EncodeRawBytes error: %v", err)
        }
    }
    let (got, err_1) = bb.decode_raw_bytes(false)
    if err_1 != nil {
        t.errorf("DecodeRawBytes error: %v", err_1)
    }
    if not bytes::equal(got, want) {
        t.errorf("got %q\nwant  %q", got, want)
    }
}

// Simple tests for strings
export function test_string_primitives(t: &testing::T) {
    let bb = &proto::Buffer {}
    let want = "now is the time"
    {
        let err = bb.encode_string_bytes(want)
        if err != nil {
            t.errorf("EncodeStringBytes error: %v", err)
        }
    }
    let (got, err_1) = bb.decode_string_bytes()
    if err_1 != nil {
        t.errorf("DecodeStringBytes error: %v", err_1)
    }
    if got != want {
        t.errorf("got %q\nwant  %q", got, want)
    }
}

// Do we catch the "required bit not set" case?
export function test_required_bit(t: &testing::T) {
    let o = &proto::Buffer {}
    let pb = &pb2::GoTest {}
    let err = o.marshal(pb)
    if err == nil {
        t.error("did not catch missing required fields")
    } else if not strings::contains(err.error(), "Kind") {
        t.error("wrong error type:", err)
    }
}

// Check that all fields are nil.
// Clearly silly, and a residue from a more interesting test with an earlier,
// different initialization property, but it once caught a compiler bug so
// it lives.
function check_initialized(pb: &pb2::GoTest, t: &testing::T) {
    when {
        (pb.f_bool_defaulted != nil) => {
            t.error("New or Reset did not set boolean:", *pb.f_bool_defaulted)
        }
        (pb.f_int32_defaulted != nil) => {
            t.error("New or Reset did not set int32:", *pb.f_int32_defaulted)
        }
        (pb.f_int64_defaulted != nil) => {
            t.error("New or Reset did not set int64:", *pb.f_int64_defaulted)
        }
        (pb.f_fixed32_defaulted != nil) => {
            t.error("New or Reset did not set fixed32:", *pb.f_fixed32_defaulted)
        }
        (pb.f_fixed64_defaulted != nil) => {
            t.error("New or Reset did not set fixed64:", *pb.f_fixed64_defaulted)
        }
        (pb.f_uint32_defaulted != nil) => {
            t.error("New or Reset did not set uint32:", *pb.f_uint32_defaulted)
        }
        (pb.f_uint64_defaulted != nil) => {
            t.error("New or Reset did not set uint64:", *pb.f_uint64_defaulted)
        }
        (pb.f_float_defaulted != nil) => {
            t.error("New or Reset did not set float:", *pb.f_float_defaulted)
        }
        (pb.f_double_defaulted != nil) => {
            t.error("New or Reset did not set double:", *pb.f_double_defaulted)
        }
        (pb.f_string_defaulted != nil) => {
            t.error("New or Reset did not set string:", *pb.f_string_defaulted)
        }
        (pb.f_bytes_defaulted != nil) => {
            t.error("New or Reset did not set bytes:", (pb.f_bytes_defaulted as string))
        }
        (pb.f_sint32_defaulted != nil) => {
            t.error("New or Reset did not set int32:", *pb.f_sint32_defaulted)
        }
        (pb.f_sint64_defaulted != nil) => {
            t.error("New or Reset did not set int64:", *pb.f_sint64_defaulted)
        }
    }
}

// Does Reset() reset?
export function test_reset(t: &testing::T) {
    let mutable pb = init_go_test(true)
    pb.f_bool_defaulted = proto::bool_val(false)
    pb.f_int32_defaulted = proto::int32_val(237)
    pb.f_int64_defaulted = proto::int64_val(12346)
    pb.f_fixed32_defaulted = proto::uint32_val(32000)
    pb.f_fixed64_defaulted = proto::uint64_val(666)
    pb.f_uint32_defaulted = proto::uint32_val(323232)
    pb.f_uint64_defaulted = nil
    pb.f_float_defaulted = nil
    pb.f_double_defaulted = proto::float64_val(0)
    pb.f_string_defaulted = proto::string_val("gotcha")
    pb.f_bytes_defaulted = ("asdfasdf" as [byte])
    pb.f_sint32_defaulted = proto::int32_val(123)
    pb.f_sint64_defaulted = proto::int64_val(789)
    pb.reset()
    check_initialized(pb, t)
}

// All required fields set, no defaults provided.
export function test_encode_decode1(t: &testing::T) {
    let pb = init_go_test(false)
    overify(t, pb, protopack::Message { protopack::Tag { number: 1, type: protopack::VARINT_TYPE }, (7 as protopack::Uvarint), protopack::Tag { number: 4, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("label" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("type" as protopack::StringValue) } as protopack::LengthPrefix), protopack::Tag { number: 10, type: protopack::VARINT_TYPE }, (true as protopack::Bool), protopack::Tag { number: 11, type: protopack::VARINT_TYPE }, (3 as protopack::Varint), protopack::Tag { number: 12, type: protopack::VARINT_TYPE }, (6 as protopack::Varint), protopack::Tag { number: 13, type: protopack::FIXED32_TYPE }, (32 as protopack::Uint32), protopack::Tag { number: 14, type: protopack::FIXED64_TYPE }, (64 as protopack::Uint64), protopack::Tag { number: 15, type: protopack::VARINT_TYPE }, (3232 as protopack::Uvarint), protopack::Tag { number: 16, type: protopack::VARINT_TYPE }, (6464 as protopack::Uvarint), protopack::Tag { number: 17, type: protopack::FIXED32_TYPE }, (3232 as protopack::Float32), protopack::Tag { number: 18, type: protopack::FIXED64_TYPE }, (6464 as protopack::Float64), protopack::Tag { number: 19, type: protopack::BYTES_TYPE }, ("string" as protopack::StringValue), protopack::Tag { number: 70, type: protopack::START_GROUP_TYPE }, protopack::Message { protopack::Tag { number: 71, type: protopack::BYTES_TYPE }, ("required" as protopack::StringValue) }, protopack::Tag { number: 70, type: protopack::END_GROUP_TYPE }, protopack::Tag { number: 101, type: protopack::BYTES_TYPE }, ("bytes" as protopack::Bytes), protopack::Tag { number: 102, type: protopack::VARINT_TYPE }, ((-32) as protopack::Svarint), protopack::Tag { number: 103, type: protopack::VARINT_TYPE }, ((-64) as protopack::Svarint), protopack::Tag { number: 104, type: protopack::FIXED32_TYPE }, ((-32) as protopack::Int32), protopack::Tag { number: 105, type: protopack::FIXED64_TYPE }, ((-64) as protopack::Int64) }.marshal())
}

// All required fields set, defaults provided.
export function test_encode_decode2(t: &testing::T) {
    let pb = init_go_test(true)
    overify(t, pb, protopack::Message { protopack::Tag { number: 1, type: protopack::VARINT_TYPE }, (7 as protopack::Uvarint), protopack::Tag { number: 4, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("label" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("type" as protopack::StringValue) } as protopack::LengthPrefix), protopack::Tag { number: 10, type: protopack::VARINT_TYPE }, (true as protopack::Bool), protopack::Tag { number: 11, type: protopack::VARINT_TYPE }, (3 as protopack::Varint), protopack::Tag { number: 12, type: protopack::VARINT_TYPE }, (6 as protopack::Varint), protopack::Tag { number: 13, type: protopack::FIXED32_TYPE }, (32 as protopack::Uint32), protopack::Tag { number: 14, type: protopack::FIXED64_TYPE }, (64 as protopack::Uint64), protopack::Tag { number: 15, type: protopack::VARINT_TYPE }, (3232 as protopack::Uvarint), protopack::Tag { number: 16, type: protopack::VARINT_TYPE }, (6464 as protopack::Uvarint), protopack::Tag { number: 17, type: protopack::FIXED32_TYPE }, (3232 as protopack::Float32), protopack::Tag { number: 18, type: protopack::FIXED64_TYPE }, (6464 as protopack::Float64), protopack::Tag { number: 19, type: protopack::BYTES_TYPE }, ("string" as protopack::StringValue), protopack::Tag { number: 40, type: protopack::VARINT_TYPE }, (true as protopack::Bool), protopack::Tag { number: 41, type: protopack::VARINT_TYPE }, (32 as protopack::Varint), protopack::Tag { number: 42, type: protopack::VARINT_TYPE }, (64 as protopack::Varint), protopack::Tag { number: 43, type: protopack::FIXED32_TYPE }, (320 as protopack::Uint32), protopack::Tag { number: 44, type: protopack::FIXED64_TYPE }, (640 as protopack::Uint64), protopack::Tag { number: 45, type: protopack::VARINT_TYPE }, (3200 as protopack::Uvarint), protopack::Tag { number: 46, type: protopack::VARINT_TYPE }, (6400 as protopack::Uvarint), protopack::Tag { number: 47, type: protopack::FIXED32_TYPE }, (314159 as protopack::Float32), protopack::Tag { number: 48, type: protopack::FIXED64_TYPE }, (271828 as protopack::Float64), protopack::Tag { number: 49, type: protopack::BYTES_TYPE }, ("hello, \"world!\"\n" as protopack::StringValue), protopack::Tag { number: 70, type: protopack::START_GROUP_TYPE }, protopack::Message { protopack::Tag { number: 71, type: protopack::BYTES_TYPE }, ("required" as protopack::StringValue) }, protopack::Tag { number: 70, type: protopack::END_GROUP_TYPE }, protopack::Tag { number: 101, type: protopack::BYTES_TYPE }, ("bytes" as protopack::Bytes), protopack::Tag { number: 102, type: protopack::VARINT_TYPE }, ((-32) as protopack::Svarint), protopack::Tag { number: 103, type: protopack::VARINT_TYPE }, ((-64) as protopack::Svarint), protopack::Tag { number: 104, type: protopack::FIXED32_TYPE }, ((-32) as protopack::Int32), protopack::Tag { number: 105, type: protopack::FIXED64_TYPE }, ((-64) as protopack::Int64), protopack::Tag { number: 401, type: protopack::BYTES_TYPE }, ("Bignose" as protopack::Bytes), protopack::Tag { number: 402, type: protopack::VARINT_TYPE }, ((-32) as protopack::Svarint), protopack::Tag { number: 403, type: protopack::VARINT_TYPE }, ((-64) as protopack::Svarint), protopack::Tag { number: 404, type: protopack::FIXED32_TYPE }, ((-32) as protopack::Int32), protopack::Tag { number: 405, type: protopack::FIXED64_TYPE }, ((-64) as protopack::Int64) }.marshal())
}

// All default fields set to their default value by hand
export function test_encode_decode3(t: &testing::T) {
    let mutable pb = init_go_test(false)
    pb.f_bool_defaulted = proto::bool_val(true)
    pb.f_int32_defaulted = proto::int32_val(32)
    pb.f_int64_defaulted = proto::int64_val(64)
    pb.f_fixed32_defaulted = proto::uint32_val(320)
    pb.f_fixed64_defaulted = proto::uint64_val(640)
    pb.f_uint32_defaulted = proto::uint32_val(3200)
    pb.f_uint64_defaulted = proto::uint64_val(6400)
    pb.f_float_defaulted = proto::float32_val(314159)
    pb.f_double_defaulted = proto::float64_val(271828)
    pb.f_string_defaulted = proto::string_val("hello, \"world!\"\n")
    pb.f_bytes_defaulted = ("Bignose" as [byte])
    pb.f_sint32_defaulted = proto::int32_val(-32)
    pb.f_sint64_defaulted = proto::int64_val(-64)
    pb.f_sfixed32_defaulted = proto::int32_val(-32)
    pb.f_sfixed64_defaulted = proto::int64_val(-64)
    overify(t, pb, protopack::Message { protopack::Tag { number: 1, type: protopack::VARINT_TYPE }, (7 as protopack::Uvarint), protopack::Tag { number: 4, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("label" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("type" as protopack::StringValue) } as protopack::LengthPrefix), protopack::Tag { number: 10, type: protopack::VARINT_TYPE }, (true as protopack::Bool), protopack::Tag { number: 11, type: protopack::VARINT_TYPE }, (3 as protopack::Varint), protopack::Tag { number: 12, type: protopack::VARINT_TYPE }, (6 as protopack::Varint), protopack::Tag { number: 13, type: protopack::FIXED32_TYPE }, (32 as protopack::Uint32), protopack::Tag { number: 14, type: protopack::FIXED64_TYPE }, (64 as protopack::Uint64), protopack::Tag { number: 15, type: protopack::VARINT_TYPE }, (3232 as protopack::Uvarint), protopack::Tag { number: 16, type: protopack::VARINT_TYPE }, (6464 as protopack::Uvarint), protopack::Tag { number: 17, type: protopack::FIXED32_TYPE }, (3232 as protopack::Float32), protopack::Tag { number: 18, type: protopack::FIXED64_TYPE }, (6464 as protopack::Float64), protopack::Tag { number: 19, type: protopack::BYTES_TYPE }, ("string" as protopack::StringValue), protopack::Tag { number: 40, type: protopack::VARINT_TYPE }, (true as protopack::Bool), protopack::Tag { number: 41, type: protopack::VARINT_TYPE }, (32 as protopack::Varint), protopack::Tag { number: 42, type: protopack::VARINT_TYPE }, (64 as protopack::Varint), protopack::Tag { number: 43, type: protopack::FIXED32_TYPE }, (320 as protopack::Uint32), protopack::Tag { number: 44, type: protopack::FIXED64_TYPE }, (640 as protopack::Uint64), protopack::Tag { number: 45, type: protopack::VARINT_TYPE }, (3200 as protopack::Uvarint), protopack::Tag { number: 46, type: protopack::VARINT_TYPE }, (6400 as protopack::Uvarint), protopack::Tag { number: 47, type: protopack::FIXED32_TYPE }, (314159 as protopack::Float32), protopack::Tag { number: 48, type: protopack::FIXED64_TYPE }, (271828 as protopack::Float64), protopack::Tag { number: 49, type: protopack::BYTES_TYPE }, ("hello, \"world!\"\n" as protopack::StringValue), protopack::Tag { number: 70, type: protopack::START_GROUP_TYPE }, protopack::Message { protopack::Tag { number: 71, type: protopack::BYTES_TYPE }, ("required" as protopack::StringValue) }, protopack::Tag { number: 70, type: protopack::END_GROUP_TYPE }, protopack::Tag { number: 101, type: protopack::BYTES_TYPE }, ("bytes" as protopack::Bytes), protopack::Tag { number: 102, type: protopack::VARINT_TYPE }, ((-32) as protopack::Svarint), protopack::Tag { number: 103, type: protopack::VARINT_TYPE }, ((-64) as protopack::Svarint), protopack::Tag { number: 104, type: protopack::FIXED32_TYPE }, ((-32) as protopack::Int32), protopack::Tag { number: 105, type: protopack::FIXED64_TYPE }, ((-64) as protopack::Int64), protopack::Tag { number: 401, type: protopack::BYTES_TYPE }, ("Bignose" as protopack::Bytes), protopack::Tag { number: 402, type: protopack::VARINT_TYPE }, ((-32) as protopack::Svarint), protopack::Tag { number: 403, type: protopack::VARINT_TYPE }, ((-64) as protopack::Svarint), protopack::Tag { number: 404, type: protopack::FIXED32_TYPE }, ((-32) as protopack::Int32), protopack::Tag { number: 405, type: protopack::FIXED64_TYPE }, ((-64) as protopack::Int64) }.marshal())
}

// All required fields set, defaults provided, all non-defaulted optional fields have values.
export function test_encode_decode4(t: &testing::T) {
    let mutable pb = init_go_test(true)
    pb.table = proto::string_val("hello")
    pb.param = proto::int32_val(7)
    pb.optional_field = init_go_test_field()
    pb.f_bool_optional = proto::bool_val(true)
    pb.f_int32_optional = proto::int32_val(32)
    pb.f_int64_optional = proto::int64_val(64)
    pb.f_fixed32_optional = proto::uint32_val(3232)
    pb.f_fixed64_optional = proto::uint64_val(6464)
    pb.f_uint32_optional = proto::uint32_val(323232)
    pb.f_uint64_optional = proto::uint64_val(646464)
    pb.f_float_optional = proto::float32_val(32.)
    pb.f_double_optional = proto::float64_val(64.)
    pb.f_string_optional = proto::string_val("hello")
    pb.f_bytes_optional = ("Bignose" as [byte])
    pb.f_sint32_optional = proto::int32_val(-32)
    pb.f_sint64_optional = proto::int64_val(-64)
    pb.f_sfixed32_optional = proto::int32_val(-32)
    pb.f_sfixed64_optional = proto::int64_val(-64)
    pb.optionalgroup = init_go_test_optional_group()
    overify(t, pb, protopack::Message { protopack::Tag { number: 1, type: protopack::VARINT_TYPE }, (7 as protopack::Uvarint), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("hello" as protopack::StringValue), protopack::Tag { number: 3, type: protopack::VARINT_TYPE }, (7 as protopack::Varint), protopack::Tag { number: 4, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("label" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("type" as protopack::StringValue) } as protopack::LengthPrefix), protopack::Tag { number: 6, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("label" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("type" as protopack::StringValue) } as protopack::LengthPrefix), protopack::Tag { number: 10, type: protopack::VARINT_TYPE }, (true as protopack::Bool), protopack::Tag { number: 11, type: protopack::VARINT_TYPE }, (3 as protopack::Varint), protopack::Tag { number: 12, type: protopack::VARINT_TYPE }, (6 as protopack::Varint), protopack::Tag { number: 13, type: protopack::FIXED32_TYPE }, (32 as protopack::Uint32), protopack::Tag { number: 14, type: protopack::FIXED64_TYPE }, (64 as protopack::Uint64), protopack::Tag { number: 15, type: protopack::VARINT_TYPE }, (3232 as protopack::Uvarint), protopack::Tag { number: 16, type: protopack::VARINT_TYPE }, (6464 as protopack::Uvarint), protopack::Tag { number: 17, type: protopack::FIXED32_TYPE }, (3232 as protopack::Float32), protopack::Tag { number: 18, type: protopack::FIXED64_TYPE }, (6464 as protopack::Float64), protopack::Tag { number: 19, type: protopack::BYTES_TYPE }, ("string" as protopack::StringValue), protopack::Tag { number: 30, type: protopack::VARINT_TYPE }, (true as protopack::Bool), protopack::Tag { number: 31, type: protopack::VARINT_TYPE }, (32 as protopack::Varint), protopack::Tag { number: 32, type: protopack::VARINT_TYPE }, (64 as protopack::Varint), protopack::Tag { number: 33, type: protopack::FIXED32_TYPE }, (3232 as protopack::Uint32), protopack::Tag { number: 34, type: protopack::FIXED64_TYPE }, (6464 as protopack::Uint64), protopack::Tag { number: 35, type: protopack::VARINT_TYPE }, (323232 as protopack::Uvarint), protopack::Tag { number: 36, type: protopack::VARINT_TYPE }, (646464 as protopack::Uvarint), protopack::Tag { number: 37, type: protopack::FIXED32_TYPE }, (32 as protopack::Float32), protopack::Tag { number: 38, type: protopack::FIXED64_TYPE }, (64 as protopack::Float64), protopack::Tag { number: 39, type: protopack::BYTES_TYPE }, ("hello" as protopack::StringValue), protopack::Tag { number: 40, type: protopack::VARINT_TYPE }, (true as protopack::Bool), protopack::Tag { number: 41, type: protopack::VARINT_TYPE }, (32 as protopack::Varint), protopack::Tag { number: 42, type: protopack::VARINT_TYPE }, (64 as protopack::Varint), protopack::Tag { number: 43, type: protopack::FIXED32_TYPE }, (320 as protopack::Uint32), protopack::Tag { number: 44, type: protopack::FIXED64_TYPE }, (640 as protopack::Uint64), protopack::Tag { number: 45, type: protopack::VARINT_TYPE }, (3200 as protopack::Uvarint), protopack::Tag { number: 46, type: protopack::VARINT_TYPE }, (6400 as protopack::Uvarint), protopack::Tag { number: 47, type: protopack::FIXED32_TYPE }, (314159 as protopack::Float32), protopack::Tag { number: 48, type: protopack::FIXED64_TYPE }, (271828 as protopack::Float64), protopack::Tag { number: 49, type: protopack::BYTES_TYPE }, ("hello, \"world!\"\n" as protopack::StringValue), protopack::Tag { number: 70, type: protopack::START_GROUP_TYPE }, protopack::Message { protopack::Tag { number: 71, type: protopack::BYTES_TYPE }, ("required" as protopack::StringValue) }, protopack::Tag { number: 70, type: protopack::END_GROUP_TYPE }, protopack::Tag { number: 90, type: protopack::START_GROUP_TYPE }, protopack::Message { protopack::Tag { number: 91, type: protopack::BYTES_TYPE }, ("optional" as protopack::StringValue) }, protopack::Tag { number: 90, type: protopack::END_GROUP_TYPE }, protopack::Tag { number: 101, type: protopack::BYTES_TYPE }, ("bytes" as protopack::Bytes), protopack::Tag { number: 102, type: protopack::VARINT_TYPE }, ((-32) as protopack::Svarint), protopack::Tag { number: 103, type: protopack::VARINT_TYPE }, ((-64) as protopack::Svarint), protopack::Tag { number: 104, type: protopack::FIXED32_TYPE }, ((-32) as protopack::Int32), protopack::Tag { number: 105, type: protopack::FIXED64_TYPE }, ((-64) as protopack::Int64), protopack::Tag { number: 301, type: protopack::BYTES_TYPE }, ("Bignose" as protopack::Bytes), protopack::Tag { number: 302, type: protopack::VARINT_TYPE }, ((-32) as protopack::Svarint), protopack::Tag { number: 303, type: protopack::VARINT_TYPE }, ((-64) as protopack::Svarint), protopack::Tag { number: 304, type: protopack::FIXED32_TYPE }, ((-32) as protopack::Int32), protopack::Tag { number: 305, type: protopack::FIXED64_TYPE }, ((-64) as protopack::Int64), protopack::Tag { number: 401, type: protopack::BYTES_TYPE }, ("Bignose" as protopack::Bytes), protopack::Tag { number: 402, type: protopack::VARINT_TYPE }, ((-32) as protopack::Svarint), protopack::Tag { number: 403, type: protopack::VARINT_TYPE }, ((-64) as protopack::Svarint), protopack::Tag { number: 404, type: protopack::FIXED32_TYPE }, ((-32) as protopack::Int32), protopack::Tag { number: 405, type: protopack::FIXED64_TYPE }, ((-64) as protopack::Int64) }.marshal())
}

// All required fields set, defaults provided, all repeated fields given two values.
export function test_encode_decode5(t: &testing::T) {
    let mutable pb = init_go_test(true)
    pb.repeated_field = ([&pb2::GoTestField]) { init_go_test_field(), init_go_test_field() }
    pb.f_bool_repeated = ([boolean]) { false, true }
    pb.f_int32_repeated = ([int32]) { 32, 33 }
    pb.f_int64_repeated = ([int64]) { 64, 65 }
    pb.f_fixed32_repeated = ([uint32]) { 3232, 3333 }
    pb.f_fixed64_repeated = ([uint64]) { 6464, 6565 }
    pb.f_uint32_repeated = ([uint32]) { 323232, 333333 }
    pb.f_uint64_repeated = ([uint64]) { 646464, 656565 }
    pb.f_float_repeated = ([float32]) { 32., 33. }
    pb.f_double_repeated = ([float]) { 64., 65. }
    pb.f_string_repeated = ([string]) { "hello", "sailor" }
    pb.f_bytes_repeated = ([[byte]]) { ("big" as [byte]), ("nose" as [byte]) }
    pb.f_sint32_repeated = ([int32]) { 32, -32 }
    pb.f_sint64_repeated = ([int64]) { 64, -64 }
    pb.f_sfixed32_repeated = ([int32]) { 32, -32 }
    pb.f_sfixed64_repeated = ([int64]) { 64, -64 }
    pb.repeatedgroup = ([&pb2::GoTest_RepeatedGroup]) { init_go_test_repeated_group(), init_go_test_repeated_group() }
    overify(t, pb, protopack::Message { protopack::Tag { number: 1, type: protopack::VARINT_TYPE }, (7 as protopack::Uvarint), protopack::Tag { number: 4, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("label" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("type" as protopack::StringValue) } as protopack::LengthPrefix), protopack::Tag { number: 5, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("label" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("type" as protopack::StringValue) } as protopack::LengthPrefix), protopack::Tag { number: 5, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("label" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("type" as protopack::StringValue) } as protopack::LengthPrefix), protopack::Tag { number: 10, type: protopack::VARINT_TYPE }, (true as protopack::Bool), protopack::Tag { number: 11, type: protopack::VARINT_TYPE }, (3 as protopack::Varint), protopack::Tag { number: 12, type: protopack::VARINT_TYPE }, (6 as protopack::Varint), protopack::Tag { number: 13, type: protopack::FIXED32_TYPE }, (32 as protopack::Uint32), protopack::Tag { number: 14, type: protopack::FIXED64_TYPE }, (64 as protopack::Uint64), protopack::Tag { number: 15, type: protopack::VARINT_TYPE }, (3232 as protopack::Uvarint), protopack::Tag { number: 16, type: protopack::VARINT_TYPE }, (6464 as protopack::Uvarint), protopack::Tag { number: 17, type: protopack::FIXED32_TYPE }, (3232 as protopack::Float32), protopack::Tag { number: 18, type: protopack::FIXED64_TYPE }, (6464 as protopack::Float64), protopack::Tag { number: 19, type: protopack::BYTES_TYPE }, ("string" as protopack::StringValue), protopack::Tag { number: 20, type: protopack::VARINT_TYPE }, (false as protopack::Bool), protopack::Tag { number: 20, type: protopack::VARINT_TYPE }, (true as protopack::Bool), protopack::Tag { number: 21, type: protopack::VARINT_TYPE }, (32 as protopack::Varint), protopack::Tag { number: 21, type: protopack::VARINT_TYPE }, (33 as protopack::Varint), protopack::Tag { number: 22, type: protopack::VARINT_TYPE }, (64 as protopack::Varint), protopack::Tag { number: 22, type: protopack::VARINT_TYPE }, (65 as protopack::Varint), protopack::Tag { number: 23, type: protopack::FIXED32_TYPE }, (3232 as protopack::Uint32), protopack::Tag { number: 23, type: protopack::FIXED32_TYPE }, (3333 as protopack::Uint32), protopack::Tag { number: 24, type: protopack::FIXED64_TYPE }, (6464 as protopack::Uint64), protopack::Tag { number: 24, type: protopack::FIXED64_TYPE }, (6565 as protopack::Uint64), protopack::Tag { number: 25, type: protopack::VARINT_TYPE }, (323232 as protopack::Uvarint), protopack::Tag { number: 25, type: protopack::VARINT_TYPE }, (333333 as protopack::Uvarint), protopack::Tag { number: 26, type: protopack::VARINT_TYPE }, (646464 as protopack::Uvarint), protopack::Tag { number: 26, type: protopack::VARINT_TYPE }, (656565 as protopack::Uvarint), protopack::Tag { number: 27, type: protopack::FIXED32_TYPE }, (32 as protopack::Float32), protopack::Tag { number: 27, type: protopack::FIXED32_TYPE }, (33 as protopack::Float32), protopack::Tag { number: 28, type: protopack::FIXED64_TYPE }, (64 as protopack::Float64), protopack::Tag { number: 28, type: protopack::FIXED64_TYPE }, (65 as protopack::Float64), protopack::Tag { number: 29, type: protopack::BYTES_TYPE }, ("hello" as protopack::StringValue), protopack::Tag { number: 29, type: protopack::BYTES_TYPE }, ("sailor" as protopack::StringValue), protopack::Tag { number: 40, type: protopack::VARINT_TYPE }, (true as protopack::Bool), protopack::Tag { number: 41, type: protopack::VARINT_TYPE }, (32 as protopack::Varint), protopack::Tag { number: 42, type: protopack::VARINT_TYPE }, (64 as protopack::Varint), protopack::Tag { number: 43, type: protopack::FIXED32_TYPE }, (320 as protopack::Uint32), protopack::Tag { number: 44, type: protopack::FIXED64_TYPE }, (640 as protopack::Uint64), protopack::Tag { number: 45, type: protopack::VARINT_TYPE }, (3200 as protopack::Uvarint), protopack::Tag { number: 46, type: protopack::VARINT_TYPE }, (6400 as protopack::Uvarint), protopack::Tag { number: 47, type: protopack::FIXED32_TYPE }, (314159 as protopack::Float32), protopack::Tag { number: 48, type: protopack::FIXED64_TYPE }, (271828 as protopack::Float64), protopack::Tag { number: 49, type: protopack::BYTES_TYPE }, ("hello, \"world!\"\n" as protopack::StringValue), protopack::Tag { number: 70, type: protopack::START_GROUP_TYPE }, protopack::Message { protopack::Tag { number: 71, type: protopack::BYTES_TYPE }, ("required" as protopack::StringValue) }, protopack::Tag { number: 70, type: protopack::END_GROUP_TYPE }, protopack::Tag { number: 80, type: protopack::START_GROUP_TYPE }, protopack::Message { protopack::Tag { number: 81, type: protopack::BYTES_TYPE }, ("repeated" as protopack::StringValue) }, protopack::Tag { number: 80, type: protopack::END_GROUP_TYPE }, protopack::Tag { number: 80, type: protopack::START_GROUP_TYPE }, protopack::Message { protopack::Tag { number: 81, type: protopack::BYTES_TYPE }, ("repeated" as protopack::StringValue) }, protopack::Tag { number: 80, type: protopack::END_GROUP_TYPE }, protopack::Tag { number: 101, type: protopack::BYTES_TYPE }, ("bytes" as protopack::Bytes), protopack::Tag { number: 102, type: protopack::VARINT_TYPE }, ((-32) as protopack::Svarint), protopack::Tag { number: 103, type: protopack::VARINT_TYPE }, ((-64) as protopack::Svarint), protopack::Tag { number: 104, type: protopack::FIXED32_TYPE }, ((-32) as protopack::Int32), protopack::Tag { number: 105, type: protopack::FIXED64_TYPE }, ((-64) as protopack::Int64), protopack::Tag { number: 201, type: protopack::BYTES_TYPE }, ("big" as protopack::Bytes), protopack::Tag { number: 201, type: protopack::BYTES_TYPE }, ("nose" as protopack::Bytes), protopack::Tag { number: 202, type: protopack::VARINT_TYPE }, (32 as protopack::Svarint), protopack::Tag { number: 202, type: protopack::VARINT_TYPE }, ((-32) as protopack::Svarint), protopack::Tag { number: 203, type: protopack::VARINT_TYPE }, (64 as protopack::Svarint), protopack::Tag { number: 203, type: protopack::VARINT_TYPE }, ((-64) as protopack::Svarint), protopack::Tag { number: 204, type: protopack::FIXED32_TYPE }, (32 as protopack::Int32), protopack::Tag { number: 204, type: protopack::FIXED32_TYPE }, ((-32) as protopack::Int32), protopack::Tag { number: 205, type: protopack::FIXED64_TYPE }, (64 as protopack::Int64), protopack::Tag { number: 205, type: protopack::FIXED64_TYPE }, ((-64) as protopack::Int64), protopack::Tag { number: 401, type: protopack::BYTES_TYPE }, ("Bignose" as protopack::Bytes), protopack::Tag { number: 402, type: protopack::VARINT_TYPE }, ((-32) as protopack::Svarint), protopack::Tag { number: 403, type: protopack::VARINT_TYPE }, ((-64) as protopack::Svarint), protopack::Tag { number: 404, type: protopack::FIXED32_TYPE }, ((-32) as protopack::Int32), protopack::Tag { number: 405, type: protopack::FIXED64_TYPE }, ((-64) as protopack::Int64) }.marshal())
}

// All required fields set, all packed repeated fields given two values.
export function test_encode_decode6(t: &testing::T) {
    let mutable pb = init_go_test(false)
    pb.f_bool_repeated_packed = ([boolean]) { false, true }
    pb.f_int32_repeated_packed = ([int32]) { 32, 33 }
    pb.f_int64_repeated_packed = ([int64]) { 64, 65 }
    pb.f_fixed32_repeated_packed = ([uint32]) { 3232, 3333 }
    pb.f_fixed64_repeated_packed = ([uint64]) { 6464, 6565 }
    pb.f_uint32_repeated_packed = ([uint32]) { 323232, 333333 }
    pb.f_uint64_repeated_packed = ([uint64]) { 646464, 656565 }
    pb.f_float_repeated_packed = ([float32]) { 32., 33. }
    pb.f_double_repeated_packed = ([float]) { 64., 65. }
    pb.f_sint32_repeated_packed = ([int32]) { 32, -32 }
    pb.f_sint64_repeated_packed = ([int64]) { 64, -64 }
    pb.f_sfixed32_repeated_packed = ([int32]) { 32, -32 }
    pb.f_sfixed64_repeated_packed = ([int64]) { 64, -64 }
    overify(t, pb, protopack::Message { protopack::Tag { number: 1, type: protopack::VARINT_TYPE }, (7 as protopack::Uvarint), protopack::Tag { number: 4, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("label" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("type" as protopack::StringValue) } as protopack::LengthPrefix), protopack::Tag { number: 10, type: protopack::VARINT_TYPE }, (true as protopack::Bool), protopack::Tag { number: 11, type: protopack::VARINT_TYPE }, (3 as protopack::Varint), protopack::Tag { number: 12, type: protopack::VARINT_TYPE }, (6 as protopack::Varint), protopack::Tag { number: 13, type: protopack::FIXED32_TYPE }, (32 as protopack::Uint32), protopack::Tag { number: 14, type: protopack::FIXED64_TYPE }, (64 as protopack::Uint64), protopack::Tag { number: 15, type: protopack::VARINT_TYPE }, (3232 as protopack::Uvarint), protopack::Tag { number: 16, type: protopack::VARINT_TYPE }, (6464 as protopack::Uvarint), protopack::Tag { number: 17, type: protopack::FIXED32_TYPE }, (3232 as protopack::Float32), protopack::Tag { number: 18, type: protopack::FIXED64_TYPE }, (6464 as protopack::Float64), protopack::Tag { number: 19, type: protopack::BYTES_TYPE }, ("string" as protopack::StringValue), protopack::Tag { number: 50, type: protopack::BYTES_TYPE }, protopack::LengthPrefix { (false as protopack::Bool), (true as protopack::Bool) }, protopack::Tag { number: 51, type: protopack::BYTES_TYPE }, protopack::LengthPrefix { (32 as protopack::Varint), (33 as protopack::Varint) }, protopack::Tag { number: 52, type: protopack::BYTES_TYPE }, protopack::LengthPrefix { (64 as protopack::Varint), (65 as protopack::Varint) }, protopack::Tag { number: 53, type: protopack::BYTES_TYPE }, protopack::LengthPrefix { (3232 as protopack::Uint32), (3333 as protopack::Uint32) }, protopack::Tag { number: 54, type: protopack::BYTES_TYPE }, protopack::LengthPrefix { (6464 as protopack::Uint64), (6565 as protopack::Uint64) }, protopack::Tag { number: 55, type: protopack::BYTES_TYPE }, protopack::LengthPrefix { (323232 as protopack::Uvarint), (333333 as protopack::Uvarint) }, protopack::Tag { number: 56, type: protopack::BYTES_TYPE }, protopack::LengthPrefix { (646464 as protopack::Uvarint), (656565 as protopack::Uvarint) }, protopack::Tag { number: 57, type: protopack::BYTES_TYPE }, protopack::LengthPrefix { (32 as protopack::Float32), (33 as protopack::Float32) }, protopack::Tag { number: 58, type: protopack::BYTES_TYPE }, protopack::LengthPrefix { (64 as protopack::Float64), (65 as protopack::Float64) }, protopack::Tag { number: 70, type: protopack::START_GROUP_TYPE }, protopack::Message { protopack::Tag { number: 71, type: protopack::BYTES_TYPE }, ("required" as protopack::StringValue) }, protopack::Tag { number: 70, type: protopack::END_GROUP_TYPE }, protopack::Tag { number: 101, type: protopack::BYTES_TYPE }, ("bytes" as protopack::Bytes), protopack::Tag { number: 102, type: protopack::VARINT_TYPE }, ((-32) as protopack::Svarint), protopack::Tag { number: 103, type: protopack::VARINT_TYPE }, ((-64) as protopack::Svarint), protopack::Tag { number: 104, type: protopack::FIXED32_TYPE }, ((-32) as protopack::Int32), protopack::Tag { number: 105, type: protopack::FIXED64_TYPE }, ((-64) as protopack::Int64), protopack::Tag { number: 502, type: protopack::BYTES_TYPE }, protopack::LengthPrefix { (32 as protopack::Svarint), ((-32) as protopack::Svarint) }, protopack::Tag { number: 503, type: protopack::BYTES_TYPE }, protopack::LengthPrefix { (64 as protopack::Svarint), ((-64) as protopack::Svarint) }, protopack::Tag { number: 504, type: protopack::BYTES_TYPE }, protopack::LengthPrefix { (32 as protopack::Int32), ((-32) as protopack::Int32) }, protopack::Tag { number: 505, type: protopack::BYTES_TYPE }, protopack::LengthPrefix { (64 as protopack::Int64), ((-64) as protopack::Int64) } }.marshal())
}

// Test that we can encode empty bytes fields.
export function test_encode_decode_bytes1(t: &testing::T) {
    let mutable pb = init_go_test(false)
    pb.f_bytes_required = ([byte])::with_length(0)
    pb.f_bytes_repeated = ([[byte]]) { ([byte])::with_length(0) }
    pb.f_bytes_optional = ([byte])::with_length(0)
    let (d, err) = proto::marshal(pb)
    if err != nil {
        t.error(err)
    }
    let pbd = &pb2::GoTest {}
    {
        let err_1 = proto::unmarshal(d, pbd)
        if err_1 != nil {
            t.error(err_1)
        }
    }
    if (pbd.f_bytes_required == nil) or (pbd.f_bytes_required.length() != 0) {
        t.error("required empty bytes field is incorrect")
    }
    if (pbd.f_bytes_repeated == nil) or ((pbd.f_bytes_repeated.length() == 1) and (pbd.f_bytes_repeated[0] == nil)) {
        t.error("repeated empty bytes field is incorrect")
    }
    if (pbd.f_bytes_optional == nil) or (pbd.f_bytes_optional.length() != 0) {
        t.error("optional empty bytes field is incorrect")
    }
}

// Test that we encode nil-valued fields of a repeated bytes field correctly.
// Since entries in a repeated field cannot be nil, nil must mean empty value.
export function test_encode_decode_bytes2(t: &testing::T) {
    let mutable pb = init_go_test(false)
    pb.f_bytes_repeated = ([[byte]]) { nil }
    let (d, err) = proto::marshal(pb)
    if err != nil {
        t.error(err)
    }
    let pbd = &pb2::GoTest {}
    {
        let err_1 = proto::unmarshal(d, pbd)
        if err_1 != nil {
            t.error(err_1)
        }
    }
    if (pbd.f_bytes_repeated.length() != 1) or (pbd.f_bytes_repeated[0] == nil) {
        t.error("Unexpected value for repeated bytes field")
    }
}

// All required fields set, defaults provided, all repeated fields given two values.
export function test_skipping_unrecognized_fields(t: &testing::T) {
    let o = &proto::Buffer {}
    let pb = init_go_test_field()
    o.marshal(pb)
    let skip = &pb2::GoSkipTest { skip_int32: proto::int32_val(32), skip_fixed32: proto::uint32_val(3232), skip_fixed64: proto::uint64_val(6464), skip_string: proto::string_val("skipper"), skipgroup: &pb2::GoSkipTest_SkipGroup { group_int32: proto::int32_val(75), group_string: proto::string_val("wxyz") } }
    o.marshal(skip)
    let pbd = &pb2::GoTestField {}
    o.unmarshal(pbd)
    let skipd = &pb2::GoSkipTest {}
    o.set_buf(pbd.xxx_unrecognized)
    o.unmarshal(skipd)
    when {
        (*skipd.skip_int32 != *skip.skip_int32) => {
            t.error("skip int32", skipd.skip_int32)
        }
        (*skipd.skip_fixed32 != *skip.skip_fixed32) => {
            t.error("skip fixed32", skipd.skip_fixed32)
        }
        (*skipd.skip_fixed64 != *skip.skip_fixed64) => {
            t.error("skip fixed64", skipd.skip_fixed64)
        }
        (*skipd.skip_string != *skip.skip_string) => {
            t.error("skip string", *skipd.skip_string)
        }
        (*skipd.skipgroup.group_int32 != *skip.skipgroup.group_int32) => {
            t.error("skip group int32", skipd.skipgroup.group_int32)
        }
        (*skipd.skipgroup.group_string != *skip.skipgroup.group_string) => {
            t.error("skip group string", *skipd.skipgroup.group_string)
        }
    }
}

// Check that unrecognized fields of a submessage are preserved.
export function test_submessage_unrecognized_fields(t: &testing::T) {
    let nm = &pb2::NewMessage { nested: &pb2::NewMessage_Nested { name: proto::string_val("Nigel"), food_group: proto::string_val("carbs") } }
    let (mutable b, mutable err) = proto::marshal(nm)
    if err != nil {
        t.fatalf("Marshal of NewMessage: %v", err)
    }
    let mutable om = &pb2::OldMessage {}
    {
        let mutable err_1 = proto::unmarshal(b, om)
        if err_1 != nil {
            t.fatalf("Unmarshal to OldMessage: %v", err_1)
        }
    }
    let exp = &pb2::OldMessage { nested: &pb2::OldMessage_Nested { name: proto::string_val("Nigel"), xxx_unrecognized: ("\x12\x05carbs" as [byte]) } }
    if not proto::equal(om, exp) {
        t.errorf("om = %v, want %v", om, exp)
    }
    om = assert_as<&pb2::OldMessage>(proto::clone(om))
    if not proto::equal(om, exp) {
        t.errorf("Clone(om) = %v, want %v", om, exp)
    }
    {
        (b, err) = proto::marshal(om)
        if err != nil {
            t.fatalf("Marshal of OldMessage: %v", err)
        }
    }
    t.logf("Marshal(%v) -> %q", om, b)
    let nm2 = &pb2::NewMessage {}
    {
        let mutable err_2 = proto::unmarshal(b, nm2)
        if err_2 != nil {
            t.fatalf("Unmarshal to NewMessage: %v", err_2)
        }
    }
    if not proto::equal(nm, nm2) {
        t.errorf("NewMessage round-trip: %v => %v", nm, nm2)
    }
}

// Check that an int32 field can be upgraded to an int64 field.
export function test_negative_int32(t: &testing::T) {
    let om = &pb2::OldMessage { num: proto::int32_val(-1) }
    let (b, err) = proto::marshal(om)
    if err != nil {
        t.fatalf("Marshal of OldMessage: %v", err)
    }
    if b.length() != 11 {
        t.errorf("%v marshaled as %q, wanted 11 bytes", om, b)
    }
    let nm = &pb2::NewMessage {}
    {
        let err_1 = proto::unmarshal(b, nm)
        if err_1 != nil {
            t.fatalf("Unmarshal to NewMessage: %v", err_1)
        }
    }
    let want = &pb2::NewMessage { num: proto::int64_val(-1) }
    if not proto::equal(nm, want) {
        t.errorf("nm = %v, want %v", nm, want)
    }
}

// Check that we can grow an array (repeated field) to have many elements.
// This test doesn't depend only on our encoding; for variety, it makes sure
// we create, encode, and decode the correct contents explicitly.  It's therefore
// a bit messier.
// This test also uses (and hence tests) the Marshal/Unmarshal functions
// instead of the methods.
export function test_big_repeated(t: &testing::T) {
    let mutable pb = init_go_test(true)
    const N = 50
    pb.repeatedgroup = ([&pb2::GoTest_RepeatedGroup])::with_length(N)
    pb.f_sint64_repeated = ([int64])::with_length(N)
    pb.f_sint32_repeated = ([int32])::with_length(N)
    pb.f_bytes_repeated = ([[byte]])::with_length(N)
    pb.f_string_repeated = ([string])::with_length(N)
    pb.f_double_repeated = ([float])::with_length(N)
    pb.f_float_repeated = ([float32])::with_length(N)
    pb.f_uint64_repeated = ([uint64])::with_length(N)
    pb.f_uint32_repeated = ([uint32])::with_length(N)
    pb.f_fixed64_repeated = ([uint64])::with_length(N)
    pb.f_fixed32_repeated = ([uint32])::with_length(N)
    pb.f_int64_repeated = ([int64])::with_length(N)
    pb.f_int32_repeated = ([int32])::with_length(N)
    pb.f_bool_repeated = ([boolean])::with_length(N)
    pb.repeated_field = ([&pb2::GoTestField])::with_length(N)
    let igtf = init_go_test_field()
    let igtrg = init_go_test_repeated_group()
    {
        let mutable i = 0
        while i < N {
            pb.repeatedgroup[i] = igtrg
            pb.f_sint64_repeated[i] = (i as int64)
            pb.f_sint32_repeated[i] = (i as int32)
            let s = fmt::sprint(i)
            pb.f_bytes_repeated[i] = (s as [byte])
            pb.f_string_repeated[i] = s
            pb.f_double_repeated[i] = (i as float)
            pb.f_float_repeated[i] = (i as float32)
            pb.f_uint64_repeated[i] = (i as uint64)
            pb.f_uint32_repeated[i] = (i as uint32)
            pb.f_fixed64_repeated[i] = (i as uint64)
            pb.f_fixed32_repeated[i] = (i as uint32)
            pb.f_int64_repeated[i] = (i as int64)
            pb.f_int32_repeated[i] = (i as int32)
            pb.f_bool_repeated[i] = (i % 2) == 0
            pb.repeated_field[i] = igtf
            i += 1
        }
    }
    let (buf, _) = proto::marshal(pb)
    let pbd = &pb2::GoTest {}
    proto::unmarshal(buf, pbd)
    {
        let mutable i_1 = (0 as uint64)
        while i_1 < N {
            when {
                (pbd.repeatedgroup[i_1] == nil) => {
                    t.error("pbd.Repeatedgroup bad")
                }
                ((pbd.f_sint64_repeated[i_1] as uint64) != i_1) => {
                    t.error("pbd.F_Sint64Repeated bad", (pbd.f_sint64_repeated[i_1] as uint64), i_1)
                }
                ((pbd.f_sint32_repeated[i_1] as uint64) != i_1) => {
                    t.error("pbd.F_Sint32Repeated bad", (pbd.f_sint32_repeated[i_1] as uint64), i_1)
                }
                not bytes::equal(pbd.f_bytes_repeated[i_1], (fmt::sprint(i_1) as [byte])) => {
                    t.error("pbd.F_BytesRepeated bad", pbd.f_bytes_repeated[i_1], i_1)
                }
                (pbd.f_string_repeated[i_1] != (fmt::sprint(i_1) as string)) => {
                    t.error("pbd.F_Sint32Repeated bad", pbd.f_string_repeated[i_1], i_1)
                }
                ((pbd.f_double_repeated[i_1] as uint64) != i_1) => {
                    t.error("pbd.F_DoubleRepeated bad", (pbd.f_double_repeated[i_1] as uint64), i_1)
                }
                ((pbd.f_float_repeated[i_1] as uint64) != i_1) => {
                    t.error("pbd.F_FloatRepeated bad", (pbd.f_float_repeated[i_1] as uint64), i_1)
                }
                (pbd.f_uint64_repeated[i_1] != i_1) => {
                    t.error("pbd.F_Uint64Repeated bad", pbd.f_uint64_repeated[i_1], i_1)
                }
                ((pbd.f_uint32_repeated[i_1] as uint64) != i_1) => {
                    t.error("pbd.F_Uint32Repeated bad", (pbd.f_uint32_repeated[i_1] as uint64), i_1)
                }
                (pbd.f_fixed64_repeated[i_1] != i_1) => {
                    t.error("pbd.F_Fixed64Repeated bad", pbd.f_fixed64_repeated[i_1], i_1)
                }
                ((pbd.f_fixed32_repeated[i_1] as uint64) != i_1) => {
                    t.error("pbd.F_Fixed32Repeated bad", (pbd.f_fixed32_repeated[i_1] as uint64), i_1)
                }
                ((pbd.f_int64_repeated[i_1] as uint64) != i_1) => {
                    t.error("pbd.F_Int64Repeated bad", (pbd.f_int64_repeated[i_1] as uint64), i_1)
                }
                ((pbd.f_int32_repeated[i_1] as uint64) != i_1) => {
                    t.error("pbd.F_Int32Repeated bad", (pbd.f_int32_repeated[i_1] as uint64), i_1)
                }
                (pbd.f_bool_repeated[i_1] != ((i_1 % 2) == 0)) => {
                    t.error("pbd.F_BoolRepeated bad", pbd.f_bool_repeated[i_1], i_1)
                }
                (pbd.repeated_field[i_1] == nil) => {
                    t.error("pbd.RepeatedField bad")
                }
            }
            i_1 += 1
        }
    }
}

export function test_bad_wire_type_unknown(t: &testing::T) {
    let b = protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("x" as protopack::Bytes), protopack::Tag { number: 1, type: protopack::FIXED32_TYPE }, (0 as protopack::Uint32), protopack::Tag { number: 1, type: protopack::VARINT_TYPE }, (11 as protopack::Varint), protopack::Tag { number: 2, type: protopack::VARINT_TYPE }, (22 as protopack::Uvarint), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("aaa" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::FIXED32_TYPE }, (33 as protopack::Uint32), protopack::Tag { number: 4, type: protopack::VARINT_TYPE }, (44 as protopack::Uvarint), protopack::Tag { number: 4, type: protopack::BYTES_TYPE }, ("bbb" as protopack::StringValue), protopack::Tag { number: 4, type: protopack::FIXED32_TYPE }, (55 as protopack::Uint32), protopack::Tag { number: 4, type: protopack::BYTES_TYPE }, ("ccc" as protopack::StringValue), protopack::Tag { number: 4, type: protopack::FIXED64_TYPE }, (66 as protopack::Uint64), protopack::Tag { number: 11, type: protopack::VARINT_TYPE }, (77 as protopack::Uvarint), protopack::Tag { number: 11, type: protopack::BYTES_TYPE }, ("ddd" as protopack::Bytes), protopack::Tag { number: 11, type: protopack::FIXED64_TYPE }, (88 as protopack::Float64), protopack::Tag { number: 11, type: protopack::FIXED32_TYPE }, (99 as protopack::Uint32) }.marshal()
    let m = &pb2::MyMessage {}
    {
        let err = proto::unmarshal(b, m)
        if err != nil {
            t.errorf("unexpected Unmarshal error: %v", err)
        }
    }
    let unknown = protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("x" as protopack::Bytes), protopack::Tag { number: 1, type: protopack::FIXED32_TYPE }, (0 as protopack::Uint32), protopack::Tag { number: 2, type: protopack::VARINT_TYPE }, (22 as protopack::Uvarint), protopack::Tag { number: 2, type: protopack::FIXED32_TYPE }, (33 as protopack::Uint32), protopack::Tag { number: 4, type: protopack::VARINT_TYPE }, (44 as protopack::Uvarint), protopack::Tag { number: 4, type: protopack::FIXED32_TYPE }, (55 as protopack::Uint32), protopack::Tag { number: 4, type: protopack::FIXED64_TYPE }, (66 as protopack::Uint64), protopack::Tag { number: 11, type: protopack::VARINT_TYPE }, (77 as protopack::Uvarint), protopack::Tag { number: 11, type: protopack::BYTES_TYPE }, ("ddd" as protopack::Bytes), protopack::Tag { number: 11, type: protopack::FIXED32_TYPE }, (99 as protopack::Uint32) }.marshal()
    if not bytes::equal(m.xxx_unrecognized, unknown) {
        t.errorf("unknown bytes mismatch:\ngot  %x\nwant %x", m.xxx_unrecognized, unknown)
    }
    proto::discard_unknown(m)
    let want = &pb2::MyMessage { count: proto::int32_val(11), name: proto::string_val("aaa"), pet: ([string]) { "bbb", "ccc" }, bigfloat: proto::float64_val(88) }
    if not proto::equal(m, want) {
        t.errorf("message mismatch:\ngot  %v\nwant %v", m, want)
    }
}

function encode_decode(t: &testing::T, in: proto::Message, out: proto::Message, msg: string) {
    let (buf, err) = proto::marshal(in)
    if err != nil {
        t.fatalf("failed marshaling %v: %v", msg, err)
    }
    {
        let err_1 = proto::unmarshal(buf, out)
        if err_1 != nil {
            t.fatalf("failed unmarshaling %v: %v", msg, err_1)
        }
    }
}

export function test_packed_non_packed_decoder_switching(t: &testing::T) {
    let (mutable np, mutable p) = (&pb2::NonPackedTest {}, &pb2::PackedTest {})
    np.a = ([int32]) { 0, 1, 1, 2, 3, 5 }
    encode_decode(t, np, p, "non-packed -> packed")
    if not reflect::deep_equal(np.a, p.b) {
        t.errorf("failed non-packed -> packed; np.A=%+v, p.B=%+v", np.a, p.b)
    }
    np.reset()
    p.b = ([int32]) { 3, 1, 4, 1, 5, 9 }
    encode_decode(t, p, np, "packed -> non-packed")
    if not reflect::deep_equal(p.b, np.a) {
        t.errorf("failed packed -> non-packed; p.B=%+v, np.A=%+v", p.b, np.a)
    }
}

export function test_proto1_repeated_group(t: &testing::T) {
    let pb = &pb2::MessageList { message: ([&pb2::MessageList_Message]) { &pb2::MessageList_Message { name: proto::string_val("blah"), count: proto::int32_val(7) }, nil } }
    let o = &proto::Buffer {}
    let err = o.marshal(pb)
    if err == nil {
        t.fatalf("expected error when marshaling repeted nil MessageList.Message")
    }
    {
        let (_, ok) = try_as<&proto::RequiredNotSetError>(err)
        if not ok {
            t.fatalf("unexpected error when marshaling: %v", err)
        }
    }
}

// Test that enums work.  Checks for a bug introduced by making enums
// named types instead of int32: newInt32FromUint64 would crash with
// a type mismatch in reflect.PointTo.
export function test_enum(t: &testing::T) {
    let mutable pb = &pb2::GoEnum {}
    pb.foo = pb2::FOO_FOO1.enum()
    let o = &proto::Buffer {}
    {
        let err = o.marshal(pb)
        if err != nil {
            t.fatal("error encoding enum:", err)
        }
    }
    let pb1 = &pb2::GoEnum {}
    {
        let err_1 = o.unmarshal(pb1)
        if err_1 != nil {
            t.fatal("error decoding enum:", err_1)
        }
    }
    if *pb1.foo != pb2::FOO_FOO1 {
        t.error("expected 7 but got ", *pb1.foo)
    }
}

// Enum types have String methods. Check that enum fields can be printed.
// We don't care what the value actually is, just as long as it doesn't crash.
export function test_printing_nil_enum_fields(t: &testing::T) {
    let pb = &pb2::GoEnum {}
    _ = fmt::sprintf("%+v", pb)
}

// Verify that absent required fields cause Marshal/Unmarshal to return errors.
export function test_required_field_enforcement(t: &testing::T) {
    let pb = &pb2::GoTestField {}
    let (_, mutable err) = proto::marshal(pb)
    if err == nil {
        t.error("marshal: expected error, got nil")
    } else if not is_required_not_set_error(err) {
        t.errorf("marshal: bad error type: %v", err)
    }
    let buf = ("\x0A\x02hi\x0A\x02hi" as [byte])
    err = proto::unmarshal(buf, pb)
    if err == nil {
        t.error("unmarshal: expected error, got nil")
    } else if not is_required_not_set_error(err) {
        t.errorf("unmarshal: bad error type: %v", err)
    }
}

// Verify that absent required fields in groups cause Marshal/Unmarshal to return errors.
export function test_required_field_enforcement_groups(t: &testing::T) {
    let pb = &pb2::GoTestRequiredGroupField { group: &pb2::GoTestRequiredGroupField_Group {} }
    {
        let (_, err) = proto::marshal(pb)
        if err == nil {
            t.error("marshal: expected error, got nil")
        } else if not is_required_not_set_error(err) {
            t.errorf("marshal: bad error type: %v", err)
        }
    }
    let buf = ([byte]) { 11, 12 }
    {
        let err_1 = proto::unmarshal(buf, pb)
        if err_1 == nil {
            t.error("unmarshal: expected error, got nil")
        } else if not is_required_not_set_error(err_1) {
            t.errorf("unmarshal: bad error type: %v", err_1)
        }
    }
}

export function test_typed_nil_marshal(t: &testing::T) {
    let m: &pb2::GoEnum = nil
    {
        let (_, err) = proto::marshal(m)
        if err != proto::err_nil {
            t.errorf("Marshal(%#v): got %v, want ErrNil", m, err)
        }
    }
}

export function test_typed_nil_marshal_in_oneof(t: &testing::T) {
    let m = &pb2::Communique { union: &pb2::Communique_Msg { msg: nil } }
    {
        let (_, err) = proto::marshal(m)
        if err == proto::err_nil {
            t.errorf("Marshal(%#v): got %v, want nil or errOneofHasNil", m, err)
        }
    }
}

// A type that implements the Marshaler interface, but is not nillable.
type NonNillableInt = uint64

export function (nni: NonNillableInt).marshal() -> ([byte], Error) {
    return (proto::encode_varint((nni as uint64)), nil)
}

export struct NNIMessage {
    nni: NonNillableInt,
}

export function (self_recv: &NNIMessage).reset() {
}

export function (self_recv: &NNIMessage).string() -> string {
    return ""
}

export function (self_recv: &NNIMessage).proto_message() {
}

export struct NMMessage {
}

export function (self_recv: &NMMessage).reset() {
}

export function (self_recv: &NMMessage).string() -> string {
    return ""
}

export function (self_recv: &NMMessage).proto_message() {
}

// Verify a type that uses the Marshaler interface, but has a nil pointer.
export function test_nil_marshaler(t: &testing::T) {
    let nmm = &NMMessage {}
    {
        let (_, err) = proto::marshal(nmm)
        if err != nil {
            t.error("unexpected error marshaling nmm: ", err)
        }
    }
    let mutable nnim = &NNIMessage {}
    nnim.nni = 7
    _ = nnim.nni
    {
        let (_, err_1) = proto::marshal(nnim)
        if err_1 != nil {
            t.error("unexpected error marshaling nnim: ", err_1)
        }
    }
}

export function test_all_set_defaults(t: &testing::T) {
    let got = &pb2::Defaults { f_nan: proto::float32_val(1.7) }
    let want = &pb2::Defaults { f_bool: proto::bool_val(true), f_int32: proto::int32_val(32), f_int64: proto::int64_val(64), f_fixed32: proto::uint32_val(320), f_fixed64: proto::uint64_val(640), f_uint32: proto::uint32_val(3200), f_uint64: proto::uint64_val(6400), f_float: proto::float32_val(314159), f_double: proto::float64_val(271828), f_string: proto::string_val("hello, \"world!\"" + "\n"), f_bytes: ("Bignose" as [byte]), f_sint32: proto::int32_val(-32), f_sint64: proto::int64_val(-64), f_enum: pb2::DEFAULTS_GREEN.enum(), f_pinf: proto::float32_val((math::inf(1) as float32)), f_ninf: proto::float32_val((math::inf(-1) as float32)), f_nan: proto::float32_val(1.7), str_zero: proto::string_val("") }
    proto::set_defaults(got)
    if not proto::equal(got, want) {
        t.errorf("SetDefaults failed\n got %v\nwant %v", got, want)
    }
}

export function test_set_defaults_with_set_field(t: &testing::T) {
    let m = &pb2::Defaults { f_int32: proto::int32_val(12) }
    proto::set_defaults(m)
    {
        let v = m.get_f_int32()
        if v != 12 {
            t.errorf("m.FInt32 = %v, want 12", v)
        }
    }
}

export function test_set_defaults_with_sub_message(t: &testing::T) {
    let got = &pb2::OtherMessage { key: proto::int64_val(123), inner: &pb2::InnerMessage { host: proto::string_val("gopher") } }
    let want = &pb2::OtherMessage { key: proto::int64_val(123), inner: &pb2::InnerMessage { host: proto::string_val("gopher"), port: proto::int32_val(4000) } }
    proto::set_defaults(got)
    if not proto::equal(got, want) {
        t.errorf("\n got %v\nwant %v", got, want)
    }
}

export function test_set_defaults_with_repeated_sub_message(t: &testing::T) {
    let got = &pb2::MyMessage { rep_inner: ([&pb2::InnerMessage]) { &pb2::InnerMessage {} } }
    let want = &pb2::MyMessage { rep_inner: ([&pb2::InnerMessage]) { &pb2::InnerMessage { port: proto::int32_val(4000) } } }
    proto::set_defaults(got)
    if not proto::equal(got, want) {
        t.errorf("\n got %v\nwant %v", got, want)
    }
}

export function test_set_default_with_repeated_non_message(t: &testing::T) {
    let got = &pb2::MyMessage { pet: ([string]) { "turtle", "wombat" } }
    let want = proto::clone(got)
    proto::set_defaults(got)
    if not proto::equal(got, want) {
        t.errorf("\n got %v\nwant %v", got, want)
    }
}

export function test_maximum_tag_number(t: &testing::T) {
    let m = &pb2::MaxTag { last_field: proto::string_val("natural goat essence") }
    let (buf, err) = proto::marshal(m)
    if err != nil {
        t.fatalf("proto.Marshal failed: %v", err)
    }
    let m2 = &pb2::MaxTag {}
    {
        let err_1 = proto::unmarshal(buf, m2)
        if err_1 != nil {
            t.fatalf("proto.Unmarshal failed: %v", err_1)
        }
    }
    {
        let (got, want) = (m2.get_last_field(), *m.last_field)
        if got != want {
            t.errorf("got %q, want %q", got, want)
        }
    }
}

export function test_json(t: &testing::T) {
    let m = &pb2::MyMessage { count: proto::int32_val(4), pet: ([string]) { "bunny", "kitty" }, inner: &pb2::InnerMessage { host: proto::string_val("cauchy") }, bikeshed: pb2::MY_MESSAGE_GREEN.enum() }
    const WANT = "{\"count\":4,\"pet\":[\"bunny\",\"kitty\"],\"inner\":{\"host\":\"cauchy\"},\"bikeshed\":1}"
    let (b, err) = json::marshal(m)
    if err != nil {
        t.fatalf("json.Marshal failed: %v", err)
    }
    let s = (b as string)
    if s != WANT {
        t.errorf("got  %s\nwant %s", s, WANT)
    }
    let received = &pb2::MyMessage {}
    {
        let err_1 = json::unmarshal(b, received)
        if err_1 != nil {
            t.fatalf("json.Unmarshal failed: %v", err_1)
        }
    }
    if not proto::equal(received, m) {
        t.fatalf("got %s, want %s", received, m)
    }
    const OLD = "{\"count\":4,\"pet\":[\"bunny\",\"kitty\"],\"inner\":{\"host\":\"cauchy\"},\"bikeshed\":\"GREEN\"}"
    received.reset()
    {
        let err_2 = json::unmarshal((OLD as [byte]), received)
        if err_2 != nil {
            t.fatalf("json.Unmarshal failed: %v", err_2)
        }
    }
    if not proto::equal(received, m) {
        t.fatalf("got %s, want %s", received, m)
    }
}

export function test_bad_wire_type(t: &testing::T) {
    let b = ([byte]) { (7 << 3) | 6 }
    let pb = &pb2::OtherMessage {}
    {
        let err = proto::unmarshal(b, pb)
        if err == nil {
            t.errorf("Unmarshal did not fail")
        }
    }
}

export function test_bytes_with_invalid_length(t: &testing::T) {
    let b = protopack::Message { protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, protopack::Denormalized { count: +1, value: (34359738367 as protopack::Uvarint) } }.marshal()
    proto::unmarshal(b, &pb2::MyMessage {})
}

export function test_length_overflow(t: &testing::T) {
    let b = protopack::Message { protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("\x01" as protopack::StringValue), protopack::Tag { number: 3, type: protopack::BYTES_TYPE }, (9223372036854775807 as protopack::Uvarint), ("\x01" as protopack::Raw) }.marshal()
    proto::unmarshal(b, &pb2::MyMessage {})
}

export function test_varint_overflow(t: &testing::T) {
    let b = protopack::Message { protopack::Tag { number: 1, type: protopack::VARINT_TYPE }, (1 as protopack::Varint), protopack::Tag { number: 3, type: protopack::BYTES_TYPE }, ("\x80\x80\x80\x80\x80\x80\x80\x80\x80\x80\x01" as protopack::Raw) }.marshal()
    {
        let err = proto::unmarshal(b, &pb2::MyMessage {})
        if err == nil {
            t.fatalf("Overflowed uint64 length without error")
        }
    }
}

export function test_bytes_with_invalid_length_in_group(t: &testing::T) {
    let b = protopack::Message { protopack::Tag { number: 775, type: protopack::START_GROUP_TYPE }, protopack::Message { protopack::Tag { number: 774, type: protopack::BYTES_TYPE }, (13654841034505509168 as protopack::Uvarint), ("" as protopack::Raw) } }.marshal()
    {
        let err = proto::unmarshal(b, &pb2::MyMessage {})
        if err == nil {
            t.fatalf("Overflowed uint64 length without error")
        }
    }
}

export function test_unmarshal_fuzz(t: &testing::T) {
    const N = 1000
    let seed = time::now().unix_nano()
    t.logf("RNG seed is %d", seed)
    let rng = rand::new(rand::new_source(seed))
    let mutable buf = ([byte])::with_length(20)
    {
        let mutable i = 0
        while i < N {
            for j in 0..<buf.length() {
                buf[j] = (rng.intn(256) as byte)
            }
            fuzz_unmarshal(t, buf)
            i += 1
        }
    }
}

export function test_merge_messages(t: &testing::T) {
    let pb = &pb2::MessageList { message: ([&pb2::MessageList_Message]) { &pb2::MessageList_Message { name: proto::string_val("x"), count: proto::int32_val(1) } } }
    let (data, err) = proto::marshal(pb)
    if err != nil {
        t.fatalf("Marshal: %v", err)
    }
    let pb1 = &pb2::MessageList {}
    {
        let err_1 = proto::unmarshal(data, pb1)
        if err_1 != nil {
            t.fatalf("first Unmarshal: %v", err_1)
        }
    }
    {
        let err_2 = proto::unmarshal(data, pb1)
        if err_2 != nil {
            t.fatalf("second Unmarshal: %v", err_2)
        }
    }
    if pb1.message.length() != 1 {
        t.errorf("two Unmarshals produced %d Messages, want 1", pb1.message.length())
    }
    let pb2_1 = &pb2::MessageList {}
    {
        let err_3 = proto::unmarshal_merge(data, pb2_1)
        if err_3 != nil {
            t.fatalf("first UnmarshalMerge: %v", err_3)
        }
    }
    {
        let err_4 = proto::unmarshal_merge(data, pb2_1)
        if err_4 != nil {
            t.fatalf("second UnmarshalMerge: %v", err_4)
        }
    }
    if pb2_1.message.length() != 2 {
        t.errorf("two UnmarshalMerges produced %d Messages, want 2", pb2_1.message.length())
    }
}

export function test_extension_marshal_order(t: &testing::T) {
    let m = &pb2::MyMessage { count: proto::int_val(123) }
    {
        let err = proto::set_extension(m, pb2::e_ext_more, &pb2::Ext { data: proto::string_val("alpha") })
        if err != nil {
            t.fatalf("SetExtension: %v", err)
        }
    }
    {
        let err_1 = proto::set_extension(m, pb2::e_ext_text, proto::string_val("aleph"))
        if err_1 != nil {
            t.fatalf("SetExtension: %v", err_1)
        }
    }
    {
        let err_2 = proto::set_extension(m, pb2::e_ext_number, proto::int32_val(1))
        if err_2 != nil {
            t.fatalf("SetExtension: %v", err_2)
        }
    }
    let mutable orig: [byte] = nil
    {
        let mutable i = 0
        while i < 100 {
            let (b, err_3) = proto::marshal(m)
            if err_3 != nil {
                t.fatalf("Marshal: %v", err_3)
            }
            if i == 0 {
                orig = b
                i += 1
                continue
            }
            if not bytes::equal(b, orig) {
                t.errorf("Bytes differ on attempt #%d", i)
            }
            i += 1
        }
    }
}

export function test_extension_map_field_marshal_deterministic(t: &testing::T) {
    let m = &pb2::MyMessage { count: proto::int_val(123) }
    {
        let err = proto::set_extension(m, pb2::e_ext_more, &pb2::Ext { map_field: ({int32: int32}) { 1: 1, 2: 2, 3: 3, 4: 4 } })
        if err != nil {
            t.fatalf("SetExtension: %v", err)
        }
    }
    let marshal = function(m_1: proto::Message) -> [byte] {
        let b: proto::Buffer = proto::Buffer {}
        b.set_deterministic(true)
        {
            let err_1 = b.marshal(m_1)
            if err_1 != nil {
                t.fatalf("Marshal failed: %v", err_1)
            }
        }
        return b.bytes()
    }
    let want = marshal(m)
    {
        let mutable i = 0
        while i < 100 {
            {
                let got = marshal(m)
                if not bytes::equal(got, want) {
                    t.errorf("Marshal produced inconsistent output with determinism enabled (pass %d).\n got %v\nwant %v", i, got, want)
                }
            }
            i += 1
        }
    }
}

export function test_unmarshal_merges_messages(t: &testing::T) {
    let a = &pb2::OtherMessage { key: proto::int64_val(123), inner: &pb2::InnerMessage { host: proto::string_val("polhode"), port: proto::int32_val(1234) } }
    let (a_data, mutable err) = proto::marshal(a)
    if err != nil {
        t.fatalf("Marshal(a): %v", err)
    }
    let b = &pb2::OtherMessage { weight: proto::float32_val(1.2), inner: &pb2::InnerMessage { host: proto::string_val("herpolhode"), connected: proto::bool_val(true) } }
    let (b_data, _tmp) = proto::marshal(b)
    err = _tmp
    if err != nil {
        t.fatalf("Marshal(b): %v", err)
    }
    let want = &pb2::OtherMessage { key: proto::int64_val(123), weight: proto::float32_val(1.2), inner: &pb2::InnerMessage { host: proto::string_val("herpolhode"), port: proto::int32_val(1234), connected: proto::bool_val(true) } }
    let got = &pb2::OtherMessage {}
    {
        let mutable err_1 = proto::unmarshal(a_data.extend(b_data), got)
        if err_1 != nil {
            t.fatalf("Unmarshal: %v", err_1)
        }
    }
    if not proto::equal(got, want) {
        t.errorf("\n got %v\nwant %v", got, want)
    }
}

export function test_unmarshal_merges_groups(t: &testing::T) {
    let a = &pb2::GroupNew { g: &pb2::GroupNew_G { x: proto::int32_val(7), y: proto::int32_val(8) } }
    let (a_data, mutable err) = proto::marshal(a)
    if err != nil {
        t.fatalf("Marshal(a): %v", err)
    }
    let b = &pb2::GroupNew { g: &pb2::GroupNew_G { x: proto::int32_val(9) } }
    let (b_data, _tmp) = proto::marshal(b)
    err = _tmp
    if err != nil {
        t.fatalf("Marshal(b): %v", err)
    }
    let want = &pb2::GroupNew { g: &pb2::GroupNew_G { x: proto::int32_val(9), y: proto::int32_val(8) } }
    let got = &pb2::GroupNew {}
    {
        let mutable err_1 = proto::unmarshal(a_data.extend(b_data), got)
        if err_1 != nil {
            t.fatalf("Unmarshal: %v", err_1)
        }
    }
    if not proto::equal(got, want) {
        t.errorf("\n got %v\nwant %v", got, want)
    }
}

export function test_encoding_sizes(t: &testing::T) {
    let tests = ([struct { m: proto::Message, n: integer }]) { struct { m: proto::Message, n: integer } { m: &pb2::Defaults { f_int32: proto::int32_val(math::MAX_INT32) }, n: 6 }, struct { m: proto::Message, n: integer } { m: &pb2::Defaults { f_int32: proto::int32_val(math::MIN_INT32) }, n: 11 }, struct { m: proto::Message, n: integer } { m: &pb2::Defaults { f_uint32: proto::uint32_val((math::MAX_INT32 as uint32) + 1) }, n: 6 }, struct { m: proto::Message, n: integer } { m: &pb2::Defaults { f_uint32: proto::uint32_val(math::MAX_UINT32) }, n: 6 } }
    for test in tests {
        let (b, err) = proto::marshal(test.m)
        if err != nil {
            t.errorf("Marshal(%v): %v", test.m, err)
            continue
        }
        if b.length() != test.n {
            t.errorf("Marshal(%v) yielded %d bytes, want %d bytes", test.m, b.length(), test.n)
        }
    }
}

export function test_required_not_set_error(t: &testing::T) {
    let mutable pb = init_go_test(false)
    pb.required_field.label = nil
    pb.f_int32_required = nil
    pb.f_int64_required = nil
    let want = protopack::Message { protopack::Tag { number: 1, type: protopack::VARINT_TYPE }, (7 as protopack::Uvarint), protopack::Tag { number: 4, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("type" as protopack::StringValue) } as protopack::LengthPrefix), protopack::Tag { number: 10, type: protopack::VARINT_TYPE }, (true as protopack::Bool), protopack::Tag { number: 13, type: protopack::FIXED32_TYPE }, (32 as protopack::Uint32), protopack::Tag { number: 14, type: protopack::FIXED64_TYPE }, (64 as protopack::Uint64), protopack::Tag { number: 15, type: protopack::VARINT_TYPE }, (3232 as protopack::Uvarint), protopack::Tag { number: 16, type: protopack::VARINT_TYPE }, (6464 as protopack::Uvarint), protopack::Tag { number: 17, type: protopack::FIXED32_TYPE }, (3232 as protopack::Float32), protopack::Tag { number: 18, type: protopack::FIXED64_TYPE }, (6464 as protopack::Float64), protopack::Tag { number: 19, type: protopack::BYTES_TYPE }, ("string" as protopack::StringValue), protopack::Tag { number: 70, type: protopack::START_GROUP_TYPE }, protopack::Message { protopack::Tag { number: 71, type: protopack::BYTES_TYPE }, ("required" as protopack::StringValue) }, protopack::Tag { number: 70, type: protopack::END_GROUP_TYPE }, protopack::Tag { number: 101, type: protopack::BYTES_TYPE }, ("bytes" as protopack::Bytes), protopack::Tag { number: 102, type: protopack::VARINT_TYPE }, ((-32) as protopack::Svarint), protopack::Tag { number: 103, type: protopack::VARINT_TYPE }, ((-64) as protopack::Svarint), protopack::Tag { number: 104, type: protopack::FIXED32_TYPE }, ((-32) as protopack::Int32), protopack::Tag { number: 105, type: protopack::FIXED64_TYPE }, ((-64) as protopack::Int64) }.marshal()
    let (mutable got, mutable err) = proto::marshal(pb)
    if not is_required_not_set_error(err) {
        t.logf("marshal-1 err = %v, want *RequiredNotSetError", err)
        t.fatalf("got %q\nwant  %q", got, want)
    }
    if not bytes::equal(got, want) {
        t.fatalf("got %q\nwant  %q", got, want)
    }
    let pbd = &pb2::GoTest {}
    err = proto::unmarshal(got, pbd)
    if not is_required_not_set_error(err) {
        t.errorf("unmarshal err = %v, want *RequiredNotSetError", err)
        t.fatalf("got %q\nwant  %q", got, want)
    }
    (got, err) = proto::marshal(pbd)
    if not is_required_not_set_error(err) {
        t.errorf("marshal-2 err = %v, want *RequiredNotSetError", err)
        t.fatalf("got %q\nwant  %q", got, want)
    }
    if not bytes::equal(got, want) {
        t.fatalf("got %q\nwant  %q", got, want)
    }
}

export function test_required_not_set_error_with_bad_wire_types(t: &testing::T) {
    {
        let err = proto::unmarshal(([byte]) { 0x08, 0x00 }, &pb2::GoEnum {})
        if err != nil {
            t.errorf("Unmarshal = %v, want nil", err)
        }
    }
    {
        let err_1 = proto::unmarshal(([byte]) { 0x0d, 0x00, 0x00, 0x00, 0x00 }, &pb2::GoEnum {})
        if err_1 == nil {
            t.errorf("Unmarshal = nil, want RequiredNotSetError")
        }
    }
    let m = &pb2::GoEnum {}
    {
        let err_2 = proto::unmarshal(([byte]) { 0x08, 0x00, 0x0d, 0x00, 0x00, 0x00, 0x00 }, m)
        if err_2 != nil {
            t.errorf("Unmarshal = %v, want nil", err_2)
        }
    }
    if not bytes::equal(m.xxx_unrecognized, ([byte]) { 0x0d, 0x00, 0x00, 0x00, 0x00 }) {
        t.errorf("expected fixed32 to appear as unknown bytes: %x", m.xxx_unrecognized)
    }
}

function fuzz_unmarshal(t: &testing::T, data: [byte]) {
    defer function() {
        {
            let e = recover()
            if e != nil {
                t.errorf("These bytes caused a panic: %+v", data)
                t.logf("Stack:\n%s", debug::stack())
                t.fail_now()
            }
        }
    }()
    let pb = &pb2::MyMessage {}
    proto::unmarshal(data, pb)
}

export function test_map_field_marshal(t: &testing::T) {
    let m = &pb2::MessageWithMap { name_mapping: ({int32: string}) { 1: "Rob", 4: "Ian", 8: "Dave" } }
    let (b, err) = proto::marshal(m)
    if err != nil {
        t.fatalf("Marshal: %v", err)
    }
    let parts = ([string]) { "\n\a\b\x01\x12\x03Rob", "\n\a\b\x04\x12\x03Ian", "\n\b\b\x08\x12\x04Dave" }
    let mutable ok = false
    for i in 0..<parts.length() {
        for j in 0..<parts.length() {
            if j == i {
                continue
            }
            for k in 0..<parts.length() {
                if (k == i) or (k == j) {
                    continue
                }
                let try = parts[i] + parts[j] + parts[k]
                if bytes::equal(b, (try as [byte])) {
                    ok = true
                    break
                }
            }
        }
    }
    if not ok {
        t.fatalf("Incorrect Marshal output.\n got %q\nwant %q (or a permutation of that)", b, parts[0] + parts[1] + parts[2])
    }
    t.logf("FYI b: %q", b)
}

export function test_map_field_deterministic_marshal(t: &testing::T) {
    let m = &pb2::MessageWithMap { name_mapping: ({int32: string}) { 1: "Rob", 4: "Ian", 8: "Dave" } }
    let marshal = function(m_1: proto::Message) -> [byte] {
        let b: proto::Buffer = proto::Buffer {}
        b.set_deterministic(true)
        {
            let err = b.marshal(m_1)
            if err != nil {
                t.fatalf("Marshal failed: %v", err)
            }
        }
        return b.bytes()
    }
    let want = marshal(m)
    {
        let mutable i = 0
        while i < 10 {
            {
                let got = marshal(m)
                if not bytes::equal(got, want) {
                    t.errorf("Marshal produced inconsistent output with determinism enabled (pass %d).\n got %v\nwant %v", i, got, want)
                }
            }
            i += 1
        }
    }
}

export function test_map_field_round_trips(t: &testing::T) {
    let m = &pb2::MessageWithMap { name_mapping: ({int32: string}) { 1: "Rob", 4: "Ian", 8: "Dave" }, msg_mapping: ({int64: &pb2::FloatingPoint}) { 0x7001: &pb2::FloatingPoint { f: proto::float64_val(2.0) } }, byte_mapping: ({boolean: [byte]}) { false: ("that's not right!" as [byte]), true: ("aye, 'tis true!" as [byte]) } }
    let (b, err) = proto::marshal(m)
    if err != nil {
        t.fatalf("Marshal: %v", err)
    }
    t.logf("FYI b: %q", b)
    let m2 = &pb2::MessageWithMap {}
    {
        let err_1 = proto::unmarshal(b, m2)
        if err_1 != nil {
            t.fatalf("Unmarshal: %v", err_1)
        }
    }
    if not proto::equal(m, m2) {
        t.errorf("Map did not survive a round trip.\ninitial: %v\n  final: %v", m, m2)
    }
}

export function test_map_field_with_nil(t: &testing::T) {
    let m1 = &pb2::MessageWithMap { msg_mapping: ({int64: &pb2::FloatingPoint}) { 1: nil } }
    let (b, mutable err) = proto::marshal(m1)
    {
        let (_, ok) = try_as<&proto::RequiredNotSetError>(err)
        if not ok {
            t.fatalf("Marshal(%v): err=%v, want RequiredNotSet", m1, err)
        }
    }
    let m2 = &pb2::MessageWithMap {}
    err = proto::unmarshal(b, m2)
    {
        let (_, ok_1) = try_as<&proto::RequiredNotSetError>(err)
        if not ok_1 {
            t.fatalf("Unmarshal(%v): err=%v, want RequiredNotSet", m1, err)
        }
    }
    if not proto::equal(m1, m2) {
        t.fatalf("roundtrip marshal/unmarshal changed message; got:\n%v\nwant:\n%v", m2, m1)
    }
}

export function test_map_field_with_nil_bytes(t: &testing::T) {
    let m1 = &pb2::MessageWithMap { byte_mapping: ({boolean: [byte]}) { false: ([byte])::with_length(0), true: nil } }
    let n = proto::size(m1)
    let (b, err) = proto::marshal(m1)
    if err != nil {
        t.fatalf("Marshal: %v", err)
    }
    if n != b.length() {
        t.errorf("Size(m1) = %d; want len(Marshal(m1)) = %d", n, b.length())
    }
    let m2 = &pb2::MessageWithMap {}
    {
        let err_1 = proto::unmarshal(b, m2)
        if err_1 != nil {
            t.fatalf("Unmarshal: %v, got these bytes: %v", err_1, b)
        }
    }
    {
        let (v, ok) = m2.byte_mapping[false]
        if not ok {
            t.error("byte_mapping[false] not present")
        } else if v.length() != 0 {
            t.errorf("byte_mapping[false] not empty: %#v", v)
        }
    }
    {
        let (v_1, ok_1) = m2.byte_mapping[true]
        if not ok_1 {
            t.error("byte_mapping[true] not present")
        } else if v_1.length() != 0 {
            t.errorf("byte_mapping[true] not empty: %#v", v_1)
        }
    }
}

export function test_decode_map_field_missing_key(t: &testing::T) {
    let b = ([byte]) { 0x0A, 0x03, 0x12, 0x01, 0x6D }
    let got = &pb2::MessageWithMap {}
    let err = proto::unmarshal(b, got)
    if err != nil {
        t.fatalf("failed to marshal map with missing key: %v", err)
    }
    let want = &pb2::MessageWithMap { name_mapping: ({int32: string}) { 0: "m" } }
    if not proto::equal(got, want) {
        t.errorf("Unmarshaled map with no key was not as expected. got: %v, want %v", got, want)
    }
}

export function test_decode_map_field_missing_value(t: &testing::T) {
    let b = protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::VARINT_TYPE }, (1 as protopack::Uvarint) } as protopack::LengthPrefix) }.marshal()
    let got = &pb2::MessageWithMap {}
    let err = proto::unmarshal(b, got)
    if err != nil {
        t.fatalf("failed to marshal map with missing value: %v", err)
    }
    let want = &pb2::MessageWithMap { name_mapping: ({int32: string}) { 1: "" } }
    if not proto::equal(got, want) {
        t.errorf("Unmarshaled map with no value was not as expected. got: %v, want %v", got, want)
    }
}

export function test_oneof(t: &testing::T) {
    let mutable m = &pb2::Communique {}
    let (mutable b, mutable err) = proto::marshal(m)
    if err != nil {
        t.fatalf("Marshal of empty message with oneof: %v", err)
    }
    if b.length() != 0 {
        t.errorf("Marshal of empty message yielded too many bytes: %v", b)
    }
    m = &pb2::Communique { union: &pb2::Communique_Name { name: "Barry" } }
    (b, err) = proto::marshal(m)
    if err != nil {
        t.fatalf("Marshal of message with oneof: %v", err)
    }
    if b.length() != 7 {
        t.errorf("Incorrect marshal of message with oneof: %v", b)
    }
    m.reset()
    {
        let mutable err_1 = proto::unmarshal(b, m)
        if err_1 != nil {
            t.fatalf("Unmarshal of message with oneof: %v", err_1)
        }
    }
    {
        let (x, ok) = try_as<&pb2::Communique_Name>(m.union)
        if not ok or (x.name != "Barry") {
            t.errorf("After round trip, Union = %+v", m.union)
        }
    }
    {
        let name = m.get_name()
        if name != "Barry" {
            t.errorf("After round trip, GetName = %q, want %q", name, "Barry")
        }
    }
    m.union = &pb2::Communique_Msg { msg: &pb2::Strings { string_field: proto::string_val("deep deep string") } }
    (b, err) = proto::marshal(m)
    if err != nil {
        t.fatalf("Marshal of message with oneof set to message: %v", err)
    }
    if b.length() != 20 {
        t.errorf("Incorrect marshal of message with oneof set to message: %v", b)
    }
    m.reset()
    {
        let mutable err_2 = proto::unmarshal(b, m)
        if err_2 != nil {
            t.fatalf("Unmarshal of message with oneof set to message: %v", err_2)
        }
    }
    let (ss, ok_1) = try_as<&pb2::Communique_Msg>(m.union)
    if not ok_1 or (ss.msg.get_string_field() != "deep deep string") {
        t.errorf("After round trip with oneof set to message, Union = %+v", m.union)
    }
}

export function test_oneof_nil_bytes(t: &testing::T) {
    let m = &pb2::Communique { union: &pb2::Communique_Data { data: nil } }
    let (b, err) = proto::marshal(m)
    if err != nil {
        t.fatalf("Marshal failed: %v", err)
    }
    let want = protopack::Message { protopack::Tag { number: 7, type: protopack::BYTES_TYPE }, ("" as protopack::Bytes) }.marshal()
    if not bytes::equal(b, want) {
        t.errorf("Wrong result of Marshal: got %x, want %x", b, want)
    }
}

export function test_inefficient_packed_bool(t: &testing::T) {
    let inp = protopack::Message { protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("\xb90" as protopack::Bytes) }.marshal()
    {
        let err = proto::unmarshal(inp, &pb2::MoreRepeated {})
        if err != nil {
            t.error(err)
        }
    }
}

// Make sure pure-reflect-based implementation handles
// []int32-[]enum conversion correctly.
export function test_repeated_enum2(t: &testing::T) {
    let pb = &pb2::RepeatedEnum { color: ([pb2::RepeatedEnum_Color]) { pb2::REPEATED_ENUM_RED } }
    let (b, mutable err) = proto::marshal(pb)
    if err != nil {
        t.fatalf("Marshal failed: %v", err)
    }
    let x = &pb2::RepeatedEnum {}
    err = proto::unmarshal(b, x)
    if err != nil {
        t.fatalf("Unmarshal failed: %v", err)
    }
    if not proto::equal(pb, x) {
        t.errorf("Incorrect result: want: %v got: %v", pb, x)
    }
}

// TestConcurrentMarshal makes sure that it is safe to marshal
// same message in multiple goroutines concurrently.
export function test_concurrent_marshal(t: &testing::T) {
    let pb = init_go_test(true)
    const N = 100
    let mutable b = ([[byte]])::with_length(N)
    let wg: sync::WaitGroup = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < N {
            wg.add(1)
            concurrently { function(i_1: integer) {
                    defer wg.done()
                    let mutable err: Error = nil
                    (b[i_1], err) = proto::marshal(pb)
                    if err != nil {
                        t.errorf("marshal error: %v", err)
                    }
                }(i) }
            i += 1
        }
    }
    wg.wait()
    {
        let mutable i_2 = 1
        while i_2 < N {
            if not bytes::equal(b[0], b[i_2]) {
                t.errorf("concurrent marshal result not same: b[0] = %v, b[%d] = %v", b[0], i_2, b[i_2])
            }
            i_2 += 1
        }
    }
}

export function test_invalid_utf8(t: &testing::T) {
    const INVALID_UTF8 = "\xde\xad\xbe\xef\x80\x00\xff"
    let tests = ([struct { label: string, proto2: proto::Message, proto3: proto::Message, want: [byte] }]) { struct { label: string, proto2: proto::Message, proto3: proto::Message, want: [byte] } { label: "Scalar", proto2: &pb2::TestUTF8 { scalar: proto::string_val(INVALID_UTF8) }, proto3: &pb3::TestUTF8 { scalar: INVALID_UTF8 }, want: ([byte]) { 0x0a, 0x07, 0xde, 0xad, 0xbe, 0xef, 0x80, 0x00, 0xff } }, struct { label: string, proto2: proto::Message, proto3: proto::Message, want: [byte] } { label: "Vector", proto2: &pb2::TestUTF8 { vector: ([string]) { INVALID_UTF8 } }, proto3: &pb3::TestUTF8 { vector: ([string]) { INVALID_UTF8 } }, want: ([byte]) { 0x12, 0x07, 0xde, 0xad, 0xbe, 0xef, 0x80, 0x00, 0xff } }, struct { label: string, proto2: proto::Message, proto3: proto::Message, want: [byte] } { label: "Oneof", proto2: &pb2::TestUTF8 { oneof: &pb2::TestUTF8_Field { field: INVALID_UTF8 } }, proto3: &pb3::TestUTF8 { oneof: &pb3::TestUTF8_Field { field: INVALID_UTF8 } }, want: ([byte]) { 0x1a, 0x07, 0xde, 0xad, 0xbe, 0xef, 0x80, 0x00, 0xff } }, struct { label: string, proto2: proto::Message, proto3: proto::Message, want: [byte] } { label: "MapKey", proto2: &pb2::TestUTF8 { map_key: ({string: int64}) { INVALID_UTF8: 0 } }, proto3: &pb3::TestUTF8 { map_key: ({string: int64}) { INVALID_UTF8: 0 } }, want: ([byte]) { 0x22, 0x0b, 0x0a, 0x07, 0xde, 0xad, 0xbe, 0xef, 0x80, 0x00, 0xff, 0x10, 0x00 } }, struct { label: string, proto2: proto::Message, proto3: proto::Message, want: [byte] } { label: "MapValue", proto2: &pb2::TestUTF8 { map_value: ({int64: string}) { 0: INVALID_UTF8 } }, proto3: &pb3::TestUTF8 { map_value: ({int64: string}) { 0: INVALID_UTF8 } }, want: ([byte]) { 0x2a, 0x0b, 0x08, 0x00, 0x12, 0x07, 0xde, 0xad, 0xbe, 0xef, 0x80, 0x00, 0xff } } }
    for tt in tests {
        let (b, mutable err) = proto::marshal(tt.proto2)
        if err != nil {
            t.errorf("Marshal(proto2.%s) = %v, want nil", tt.label, err)
        }
        if not bytes::equal(b, tt.want) {
            t.errorf("Marshal(proto2.%s) = %x, want %x", tt.label, b, tt.want)
        }
        let mutable m = proto::clone(tt.proto2)
        m.reset()
        {
            err = proto::unmarshal(tt.want, m)
            if err != nil {
                t.errorf("Unmarshal(proto2.%s) = %v, want nil", tt.label, err)
            }
        }
        if not proto::equal(m, tt.proto2) {
            t.errorf("proto2.%s: output mismatch:\ngot  %v\nwant %v", tt.label, m, tt.proto2)
        }
        {
            let (_, mutable err_1) = proto::marshal(tt.proto3)
            if err_1 == nil {
                t.errorf("Marshal(proto3.%s) = %v, want non-nil", tt.label, err_1)
            }
        }
        m = proto::clone(tt.proto3)
        m.reset()
        {
            let mutable err_2 = proto::unmarshal(tt.want, m)
            if err_2 == nil {
                t.errorf("Unmarshal(proto3.%s) = %v, want non-nil", tt.label, err_2)
            }
        }
    }
}

export function test_required(t: &testing::T) {
    let mutable m = &pb2::GoTest { f_bool_required: proto::bool_val(true) }
    let (got, mutable err) = proto::marshal(m)
    if not is_required_not_set_error(err) {
        t.errorf("Marshal() = %v, want RequiredNotSetError error", err)
    }
    {
        let want = ([byte]) { 0x50, 0x01 }
        if not bytes::equal(got, want) {
            t.errorf("Marshal() = %x, want %x", got, want)
        }
    }
    m = &pb2::GoTest {}
    err = proto::unmarshal(got, m)
    if not is_required_not_set_error(err) {
        t.errorf("Marshal() = %v, want RequiredNotSetError error", err)
    }
    if not m.get_f_bool_required() {
        t.error("m.F_BoolRequired = false, want true")
    }
}

export function test_unknown_v2(t: &testing::T) {
    let m = &tspb::Timestamp {}
    m.proto_reflect().set_unknown(("\x92\x4d\x12unknown field 1234" as [byte]))
    let got = proto::compact_text_string(m)
    if not strings::contains(got, "unknown field 1234") {
        t.errorf("got %q, want contains %q", got, "unknown field 1234")
    }
}

function test_msg() -> &pb2::GoTest {
    let mutable pb = init_go_test(true)
    const N = 1000
    pb.f_int32_repeated = ([int32])::with_length(N)
    pb.f_double_repeated = ([float])::with_length(N)
    {
        let mutable i = 0
        while i < N {
            pb.f_int32_repeated[i] = (i as int32)
            pb.f_double_repeated[i] = (i as float)
            i += 1
        }
    }
    return pb
}

function bytes_msg() -> &pb2::GoTest {
    let mutable pb = init_go_test(true)
    let mutable buf = ([byte])::with_length(4000)
    for i in 0..<buf.length() {
        buf[i] = (i as byte)
    }
    pb.f_bytes_defaulted = buf
    return pb
}

function benchmark_marshal(b: &testing::B, pb: proto::Message, marshal: (proto::Message) -> ([byte], Error)) {
    let (d, _) = marshal(pb)
    b.set_bytes((d.length() as int64))
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            marshal(pb)
            i += 1
        }
    }
}

function benchmark_buffer_marshal(b: &testing::B, pb: proto::Message) {
    let p = proto::new_buffer(nil)
    benchmark_marshal(b, pb, function(pb0: proto::Message) -> ([byte], Error) {
        p.reset()
        let err = p.marshal(pb0)
        return (p.bytes(), err)
    })
}

function benchmark_size(b: &testing::B, pb: proto::Message) {
    benchmark_marshal(b, pb, function(pb0: proto::Message) -> ([byte], Error) {
        proto::size(pb)
        return (nil, nil)
    })
}

export function test_proto3_zero_values(t: &testing::T) {
    let tests = ([struct { desc: string, m: proto::Message }]) { struct { desc: string, m: proto::Message } { desc: "zero message", m: &pb3::Message {} }, struct { desc: string, m: proto::Message } { desc: "empty bytes field", m: &pb3::Message { data: ([byte])::with_length(0) } } }
    for test in tests {
        let (b, err) = proto::marshal(test.m)
        if err != nil {
            t.errorf("%s: proto.Marshal: %v", test.desc, err)
            continue
        }
        if b.length() > 0 {
            t.errorf("%s: Encoding is non-empty: %q", test.desc, b)
        }
    }
}

export function test_round_trip_proto3(t: &testing::T) {
    let m = &pb3::Message { name: "David", hilarity: pb3::MESSAGE_PUNS, height_in_cm: 178, data: ("roboto" as [byte]), result_count: 47, true_scotsman: true, score: 8.1, key: ([uint64]) { 1, 0xdeadbeef }, nested: &pb3::Nested { bunny: "Monty" } }
    t.logf(" m: %v", m)
    let (b, err) = proto::marshal(m)
    if err != nil {
        t.fatalf("proto.Marshal: %v", err)
    }
    t.logf(" b: %q", b)
    let m2 = &pb3::Message {}
    {
        let err_1 = proto::unmarshal(b, m2)
        if err_1 != nil {
            t.fatalf("proto.Unmarshal: %v", err_1)
        }
    }
    t.logf("m2: %v", m2)
    if not proto::equal(m, m2) {
        t.errorf("proto.Equal returned false:\n m: %v\nm2: %v", m, m2)
    }
}

export function test_getters_for_basic_types_exist(t: &testing::T) {
    let m: pb3::Message = pb3::Message {}
    {
        let got = m.get_nested().get_bunny()
        if got != "" {
            t.errorf("m.GetNested().GetBunny() = %q, want empty string", got)
        }
    }
    {
        let got_1 = m.get_nested().get_cute()
        if got_1 {
            t.errorf("m.GetNested().GetCute() = %t, want false", got_1)
        }
    }
}

export function test_proto3_set_defaults(t: &testing::T) {
    let in = &pb3::Message { terrain: ({string: &pb3::Nested}) { "meadow": &pb3::Nested {} }, proto2_field: &pb2::SubDefaults {}, proto2_value: ({string: &pb2::SubDefaults}) { "badlands": &pb2::SubDefaults {} } }
    let got = assert_as<&pb3::Message>(proto::clone(in))
    proto::set_defaults(got)
    let want = &pb3::Message { terrain: ({string: &pb3::Nested}) { "meadow": &pb3::Nested {} }, proto2_field: &pb2::SubDefaults { n: proto::int64_val(7) }, proto2_value: ({string: &pb2::SubDefaults}) { "badlands": &pb2::SubDefaults { n: proto::int64_val(7) } } }
    if not proto::equal(got, want) {
        t.errorf("with in = %v\nproto.SetDefaults(in) =>\ngot %v\nwant %v", in, got, want)
    }
}

export function test_unknown_field_preservation(t: &testing::T) {
    let b1 = "\x0a\x05David"
    let b2 = "\xc2\x0c\x06Google"
    let b = ((b1 + b2) as [byte])
    let m = &pb3::Message {}
    {
        let err = proto::unmarshal(b, m)
        if err != nil {
            t.fatalf("proto.Unmarshal: %v", err)
        }
    }
    if not bytes::equal(m.xxx_unrecognized, (b2 as [byte])) {
        t.fatalf("mismatching unknown fields:\ngot  %q\nwant %q", m.xxx_unrecognized, b2)
    }
}

export function test_map(t: &testing::T) {
    let b = protopack::Message { protopack::Tag { number: 20, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("Key1" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("Val1" as protopack::StringValue) } as protopack::LengthPrefix), protopack::Tag { number: 20, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("Key2" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("Val2a" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("Val2" as protopack::StringValue) } as protopack::LengthPrefix), protopack::Tag { number: 20, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("Key3" as protopack::StringValue), protopack::Tag { number: 1, type: protopack::FIXED32_TYPE }, (5 as protopack::Uint32), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("Val3b" as protopack::StringValue), protopack::Tag { number: 3, type: protopack::BYTES_TYPE }, ("Val3a" as protopack::Bytes), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("Val3" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::FIXED32_TYPE }, (5 as protopack::Uint32) } as protopack::LengthPrefix), protopack::Tag { number: 20, type: protopack::BYTES_TYPE }, protopack::LengthPrefix::with_length(0), protopack::Tag { number: 20, type: protopack::BYTES_TYPE }, (protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("Key4" as protopack::StringValue), protopack::Tag { number: 2, type: protopack::START_GROUP_TYPE }, protopack::Message { protopack::Tag { number: 1, type: protopack::BYTES_TYPE }, ("SomeURL" as protopack::Bytes), protopack::Tag { number: 2, type: protopack::BYTES_TYPE }, ("SomeTitle" as protopack::Bytes), protopack::Tag { number: 3, type: protopack::BYTES_TYPE }, ("Snippet1" as protopack::Bytes) }, protopack::Tag { number: 2, type: protopack::END_GROUP_TYPE } } as protopack::LengthPrefix) }.marshal()
    let m: pb3::Message = pb3::Message {}
    {
        let err = proto::unmarshal(b, &m)
        if err != nil {
            t.fatalf("proto.Unmarshal error: %v", err)
        }
    }
    let got = m.string_map
    let want = ({string: string}) { "": "", "Key1": "Val1", "Key2": "Val2", "Key3": "Val3", "Key4": "" }
    if not reflect::deep_equal(got, want) {
        t.errorf("maps differ:\ngot  %#v\nwant %#v", got, want)
    }
}

function marshalled() -> [byte] {
    let mutable m = &pb3::IntMaps {}
    {
        let mutable i = 0
        while i < 1000 {
            m.maps = m.maps.appending(&pb3::IntMap { rtt: ({int32: int32}) { 1: 2 } })
            i += 1
        }
    }
    let (b, err) = proto::marshal(m)
    if err != nil {
        panic(fmt::sprintf("Can't marshal %+v: %v", m, err))
    }
    return b
}

let message_with_extension1 = &pb2::MyMessage { count: proto::int32_val(7) }

// messageWithExtension2 is in equal_test.go.
let message_with_extension3 = &pb2::MyMessage { count: proto::int32_val(8) }

function init() {
    {
        let err = proto::set_extension(message_with_extension1, pb2::e_ext_more, &pb2::Ext { data: proto::string_val("Abbott") })
        if err != nil {
            log::panicf("proto.SetExtension: %v", err)
        }
    }
    {
        let err_1 = proto::set_extension(message_with_extension3, pb2::e_ext_more, &pb2::Ext { data: proto::string_val("Costello") })
        if err_1 != nil {
            log::panicf("proto.SetExtension: %v", err_1)
        }
    }
    proto::marshal(message_with_extension3)
}

// non-pointer custom message
struct NonptrMessage {
}

export function (m: NonptrMessage).proto_message() {
}

export function (m: NonptrMessage).reset() {
}

export function (m: NonptrMessage).string() -> string {
    return ""
}

export function (m: NonptrMessage).marshal() -> ([byte], Error) {
    return (([byte]) { 42 }, nil)
}

export let size_tests = ([struct { desc: string, pb: proto::Message }]) { struct { desc: string, pb: proto::Message } { desc: "empty", pb: &pb2::OtherMessage {} }, struct { desc: string, pb: proto::Message } { desc: "bool", pb: &pb2::Defaults { f_bool: proto::bool_val(true) } }, struct { desc: string, pb: proto::Message } { desc: "int32", pb: &pb2::Defaults { f_int32: proto::int32_val(12) } }, struct { desc: string, pb: proto::Message } { desc: "negative int32", pb: &pb2::Defaults { f_int32: proto::int32_val(-1) } }, struct { desc: string, pb: proto::Message } { desc: "small int64", pb: &pb2::Defaults { f_int64: proto::int64_val(1) } }, struct { desc: string, pb: proto::Message } { desc: "big int64", pb: &pb2::Defaults { f_int64: proto::int64_val(1 << 20) } }, struct { desc: string, pb: proto::Message } { desc: "negative int64", pb: &pb2::Defaults { f_int64: proto::int64_val(-1) } }, struct { desc: string, pb: proto::Message } { desc: "fixed32", pb: &pb2::Defaults { f_fixed32: proto::uint32_val(71) } }, struct { desc: string, pb: proto::Message } { desc: "fixed64", pb: &pb2::Defaults { f_fixed64: proto::uint64_val(72) } }, struct { desc: string, pb: proto::Message } { desc: "uint32", pb: &pb2::Defaults { f_uint32: proto::uint32_val(123) } }, struct { desc: string, pb: proto::Message } { desc: "uint64", pb: &pb2::Defaults { f_uint64: proto::uint64_val(124) } }, struct { desc: string, pb: proto::Message } { desc: "float", pb: &pb2::Defaults { f_float: proto::float32_val(12.6) } }, struct { desc: string, pb: proto::Message } { desc: "double", pb: &pb2::Defaults { f_double: proto::float64_val(13.9) } }, struct { desc: string, pb: proto::Message } { desc: "string", pb: &pb2::Defaults { f_string: proto::string_val("niles") } }, struct { desc: string, pb: proto::Message } { desc: "bytes", pb: &pb2::Defaults { f_bytes: ("wowsa" as [byte]) } }, struct { desc: string, pb: proto::Message } { desc: "bytes, empty", pb: &pb2::Defaults { f_bytes: ([byte])::with_length(0) } }, struct { desc: string, pb: proto::Message } { desc: "sint32", pb: &pb2::Defaults { f_sint32: proto::int32_val(65) } }, struct { desc: string, pb: proto::Message } { desc: "sint64", pb: &pb2::Defaults { f_sint64: proto::int64_val(67) } }, struct { desc: string, pb: proto::Message } { desc: "enum", pb: &pb2::Defaults { f_enum: pb2::DEFAULTS_BLUE.enum() } }, struct { desc: string, pb: proto::Message } { desc: "empty repeated bool", pb: &pb2::MoreRepeated { bools: ([boolean])::with_length(0) } }, struct { desc: string, pb: proto::Message } { desc: "repeated bool", pb: &pb2::MoreRepeated { bools: ([boolean]) { false, true, true, false } } }, struct { desc: string, pb: proto::Message } { desc: "packed repeated bool", pb: &pb2::MoreRepeated { bools_packed: ([boolean]) { false, true, true, false, true, true, true } } }, struct { desc: string, pb: proto::Message } { desc: "repeated int32", pb: &pb2::MoreRepeated { ints: ([int32]) { 1, 12203, 1729, -1 } } }, struct { desc: string, pb: proto::Message } { desc: "repeated int32 packed", pb: &pb2::MoreRepeated { ints_packed: ([int32]) { 1, 12203, 1729 } } }, struct { desc: string, pb: proto::Message } { desc: "repeated int64 packed", pb: &pb2::MoreRepeated { int64_s_packed: ([int64]) { 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62, 1 << 62 } } }, struct { desc: string, pb: proto::Message } { desc: "repeated string", pb: &pb2::MoreRepeated { strings: ([string]) { "r", "ken", "gri" } } }, struct { desc: string, pb: proto::Message } { desc: "repeated fixed", pb: &pb2::MoreRepeated { fixeds: ([uint32]) { 1, 2, 3, 4 } } }, struct { desc: string, pb: proto::Message } { desc: "nested", pb: &pb2::OldMessage { nested: &pb2::OldMessage_Nested { name: proto::string_val("whatever") } } }, struct { desc: string, pb: proto::Message } { desc: "group", pb: &pb2::GroupOld { g: &pb2::GroupOld_G { x: proto::int32_val(12345) } } }, struct { desc: string, pb: proto::Message } { desc: "unrecognized", pb: &pb2::MoreRepeated { xxx_unrecognized: ([byte]) { (13 << 3) | 0, 4 } } }, struct { desc: string, pb: proto::Message } { desc: "extension (unencoded)", pb: message_with_extension1 }, struct { desc: string, pb: proto::Message } { desc: "extension (encoded)", pb: message_with_extension3 }, struct { desc: string, pb: proto::Message } { desc: "proto3 empty", pb: &pb3::Message {} }, struct { desc: string, pb: proto::Message } { desc: "proto3 bool", pb: &pb3::Message { true_scotsman: true } }, struct { desc: string, pb: proto::Message } { desc: "proto3 int64", pb: &pb3::Message { result_count: 1 } }, struct { desc: string, pb: proto::Message } { desc: "proto3 uint32", pb: &pb3::Message { height_in_cm: 123 } }, struct { desc: string, pb: proto::Message } { desc: "proto3 float", pb: &pb3::Message { score: 12.6 } }, struct { desc: string, pb: proto::Message } { desc: "proto3 string", pb: &pb3::Message { name: "Snezana" } }, struct { desc: string, pb: proto::Message } { desc: "proto3 bytes", pb: &pb3::Message { data: ("wowsa" as [byte]) } }, struct { desc: string, pb: proto::Message } { desc: "proto3 bytes, empty", pb: &pb3::Message { data: ([byte])::with_length(0) } }, struct { desc: string, pb: proto::Message } { desc: "proto3 enum", pb: &pb3::Message { hilarity: pb3::MESSAGE_PUNS } }, struct { desc: string, pb: proto::Message } { desc: "proto3 map field with empty bytes", pb: &pb3::MessageWithMap { byte_mapping: ({boolean: [byte]}) { false: ([byte])::with_length(0) } } }, struct { desc: string, pb: proto::Message } { desc: "map field", pb: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 1: "Rob", 7: "Andrew" } } }, struct { desc: string, pb: proto::Message } { desc: "map field with message", pb: &pb2::MessageWithMap { msg_mapping: ({int64: &pb2::FloatingPoint}) { 0x7001: &pb2::FloatingPoint { f: proto::float64_val(2.0) } } } }, struct { desc: string, pb: proto::Message } { desc: "map field with bytes", pb: &pb2::MessageWithMap { byte_mapping: ({boolean: [byte]}) { true: ("this time for sure" as [byte]) } } }, struct { desc: string, pb: proto::Message } { desc: "map field with empty bytes", pb: &pb2::MessageWithMap { byte_mapping: ({boolean: [byte]}) { true: ([byte])::with_length(0) } } }, struct { desc: string, pb: proto::Message } { desc: "map field with big entry", pb: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 8: strings::repeat("x", 125) } } }, struct { desc: string, pb: proto::Message } { desc: "map field with big key and val", pb: &pb2::MessageWithMap { str_to_str: ({string: string}) { strings::repeat("x", 70): strings::repeat("y", 70) } } }, struct { desc: string, pb: proto::Message } { desc: "map field with big numeric key", pb: &pb2::MessageWithMap { name_mapping: ({int32: string}) { 0xf00d: "om nom nom" } } }, struct { desc: string, pb: proto::Message } { desc: "oneof not set", pb: &pb2::Oneof {} }, struct { desc: string, pb: proto::Message } { desc: "oneof bool", pb: &pb2::Oneof { union: &pb2::Oneof_F_Bool { f_bool: true } } }, struct { desc: string, pb: proto::Message } { desc: "oneof zero int32", pb: &pb2::Oneof { union: &pb2::Oneof_F_Int32 { f_int32: 0 } } }, struct { desc: string, pb: proto::Message } { desc: "oneof big int32", pb: &pb2::Oneof { union: &pb2::Oneof_F_Int32 { f_int32: 1 << 20 } } }, struct { desc: string, pb: proto::Message } { desc: "oneof int64", pb: &pb2::Oneof { union: &pb2::Oneof_F_Int64 { f_int64: 42 } } }, struct { desc: string, pb: proto::Message } { desc: "oneof fixed32", pb: &pb2::Oneof { union: &pb2::Oneof_F_Fixed32 { f_fixed32: 43 } } }, struct { desc: string, pb: proto::Message } { desc: "oneof fixed64", pb: &pb2::Oneof { union: &pb2::Oneof_F_Fixed64 { f_fixed64: 44 } } }, struct { desc: string, pb: proto::Message } { desc: "oneof uint32", pb: &pb2::Oneof { union: &pb2::Oneof_F_Uint32 { f_uint32: 45 } } }, struct { desc: string, pb: proto::Message } { desc: "oneof uint64", pb: &pb2::Oneof { union: &pb2::Oneof_F_Uint64 { f_uint64: 46 } } }, struct { desc: string, pb: proto::Message } { desc: "oneof float", pb: &pb2::Oneof { union: &pb2::Oneof_F_Float { f_float: 47.1 } } }, struct { desc: string, pb: proto::Message } { desc: "oneof double", pb: &pb2::Oneof { union: &pb2::Oneof_F_Double { f_double: 48.9 } } }, struct { desc: string, pb: proto::Message } { desc: "oneof string", pb: &pb2::Oneof { union: &pb2::Oneof_F_String { f_string: "Rhythmic Fman" } } }, struct { desc: string, pb: proto::Message } { desc: "oneof bytes", pb: &pb2::Oneof { union: &pb2::Oneof_F_Bytes { f_bytes: ("let go" as [byte]) } } }, struct { desc: string, pb: proto::Message } { desc: "oneof sint32", pb: &pb2::Oneof { union: &pb2::Oneof_F_Sint32 { f_sint32: 50 } } }, struct { desc: string, pb: proto::Message } { desc: "oneof sint64", pb: &pb2::Oneof { union: &pb2::Oneof_F_Sint64 { f_sint64: 51 } } }, struct { desc: string, pb: proto::Message } { desc: "oneof enum", pb: &pb2::Oneof { union: &pb2::Oneof_F_Enum { f_enum: pb2::MY_MESSAGE_BLUE } } }, struct { desc: string, pb: proto::Message } { desc: "message for oneof", pb: &pb2::GoTestField { label: proto::string_val("k"), type: proto::string_val("v") } }, struct { desc: string, pb: proto::Message } { desc: "oneof message", pb: &pb2::Oneof { union: &pb2::Oneof_F_Message { f_message: &pb2::GoTestField { label: proto::string_val("k"), type: proto::string_val("v") } } } }, struct { desc: string, pb: proto::Message } { desc: "oneof group", pb: &pb2::Oneof { union: &pb2::Oneof_FGroup { f_group: &pb2::Oneof_F_Group { x: proto::int32_val(52) } } } }, struct { desc: string, pb: proto::Message } { desc: "oneof largest tag", pb: &pb2::Oneof { union: &pb2::Oneof_F_Largest_Tag { f_largest_tag: 1 } } }, struct { desc: string, pb: proto::Message } { desc: "multiple oneofs", pb: &pb2::Oneof { union: &pb2::Oneof_F_Int32 { f_int32: 1 }, tormato: &pb2::Oneof_Value { value: 2 } } }, struct { desc: string, pb: proto::Message } { desc: "non-pointer message", pb: NonptrMessage {} } }

export function test_size(t: &testing::T) {
    for tc in size_tests {
        t.run(tc.desc, function(t_1: &testing::T) {
            let size = proto::size(tc.pb)
            let (b, err) = proto::marshal(tc.pb)
            if err != nil {
                t_1.errorf("%v: Marshal failed: %v", tc.desc, err)
                return
            }
            if size != b.length() {
                t_1.errorf("%v: Size(%v) = %d, want %d", tc.desc, tc.pb, size, b.length())
                t_1.logf("%v: bytes: %#v", tc.desc, b)
            }
        })
    }
}

export function test_varint_size(t: &testing::T) {
    let test_cases = ([struct { n: uint64, size: integer }]) { struct { n: uint64, size: integer } { n: 0, size: 1 }, struct { n: uint64, size: integer } { n: 1, size: 1 }, struct { n: uint64, size: integer } { n: 127, size: 1 }, struct { n: uint64, size: integer } { n: 128, size: 2 }, struct { n: uint64, size: integer } { n: 16383, size: 2 }, struct { n: uint64, size: integer } { n: 16384, size: 3 }, struct { n: uint64, size: integer } { n: math::MAX_INT64, size: 9 }, struct { n: uint64, size: integer } { n: math::MAX_INT64 + 1, size: 10 } }
    for tc in test_cases {
        let size = proto::size_varint(tc.n)
        if size != tc.size {
            t.errorf("sizeVarint(%d) = %d, want %d", tc.n, size, tc.size)
        }
    }
}
