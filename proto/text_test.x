// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto_test

import bytes
import errors
import math
import strings
import sync
import testing
import "github.com/golang/protobuf/proto"
import "github.com/google/go-cmp/cmp"
import "github.com/golang/protobuf/internal/testprotos/proto2_proto" as pb2
import "github.com/golang/protobuf/internal/testprotos/proto3_proto" as pb3
import "github.com/golang/protobuf/ptypes/any" as anypb

let expanded_marshaler = proto::TextMarshaler { expand_any: true }
let expanded_compact_marshaler = proto::TextMarshaler { compact: true, expand_any: true }

// anyEqual reports whether two messages which may be google.protobuf.Any or may
// contain google.protobuf.Any fields are equal. We can't use proto.Equal for
// comparison, because semantically equivalent messages may be marshaled to
// binary in different tag order. Instead, trust that TextMarshaler with
// ExpandAny option works and compare the text marshaling results.
function any_equal(got: proto::Message, want: proto::Message) -> boolean {
    if proto::equal(got, want) {
        return true
    }
    let g = expanded_marshaler.text(got)
    let w = expanded_marshaler.text(want)
    return g == w
}

struct Golden {
    m: proto::Message,
    t: string,
    c: string,
}

let golden_messages = make_golden()

function make_golden() -> [Golden] {
    let nested = &pb3::Nested { bunny: "Monty" }
    let (nb, mutable err) = proto::marshal(nested)
    if err != nil {
        panic(err)
    }
    let m1 = &pb3::Message { name: "David", result_count: 47, anything: &anypb::AnyType { type_url: "type.googleapis.com/" + proto::message_name(nested), value: nb } }
    let m2 = &pb3::Message { name: "David", result_count: 47, anything: &anypb::AnyType { type_url: "http://[::1]/type.googleapis.com/" + proto::message_name(nested), value: nb } }
    let m3 = &pb3::Message { name: "David", result_count: 47, anything: &anypb::AnyType { type_url: "type.googleapis.com/\"/" + proto::message_name(nested), value: nb } }
    let m4 = &pb3::Message { name: "David", result_count: 47, anything: &anypb::AnyType { type_url: "type.googleapis.com/a/path/" + proto::message_name(nested), value: nb } }
    let m5 = &anypb::AnyType { type_url: "type.googleapis.com/" + proto::message_name(nested), value: nb }
    let any1 = &pb2::MyMessage { count: proto::int32_val(47), name: proto::string_val("David") }
    proto::set_extension(any1, pb2::e_ext_more, &pb2::Ext { data: proto::string_val("foo") })
    proto::set_extension(any1, pb2::e_ext_text, proto::string_val("bar"))
    let (any1b, _tmp) = proto::marshal(any1)
    err = _tmp
    if err != nil {
        panic(err)
    }
    let any2 = &pb2::MyMessage { count: proto::int32_val(42), bikeshed: pb2::MY_MESSAGE_GREEN.enum(), rep_bytes: ([[byte]]) { ("roboto" as [byte]) } }
    proto::set_extension(any2, pb2::e_ext_more, &pb2::Ext { data: proto::string_val("baz") })
    let (any2b, _tmp_1) = proto::marshal(any2)
    err = _tmp_1
    if err != nil {
        panic(err)
    }
    let m6 = &pb3::Message { name: "David", result_count: 47, anything: &anypb::AnyType { type_url: "type.googleapis.com/" + proto::message_name(any1), value: any1b }, many_things: ([&anypb::AnyType]) { &anypb::AnyType { type_url: "type.googleapis.com/" + proto::message_name(any2), value: any2b }, &anypb::AnyType { type_url: "type.googleapis.com/" + proto::message_name(any1), value: any1b } } }
    const M1_GOLDEN = "\nname: \"David\"\nresult_count: 47\nanything: <\n  [type.googleapis.com/proto3_test.Nested]: <\n    bunny: \"Monty\"\n  >\n>\n"
    const M2_GOLDEN = "\nname: \"David\"\nresult_count: 47\nanything: <\n  [\"http://[::1]/type.googleapis.com/proto3_test.Nested\"]: <\n    bunny: \"Monty\"\n  >\n>\n"
    const M3_GOLDEN = "\nname: \"David\"\nresult_count: 47\nanything: <\n  [\"type.googleapis.com/\\\"/proto3_test.Nested\"]: <\n    bunny: \"Monty\"\n  >\n>\n"
    const M4_GOLDEN = "\nname: \"David\"\nresult_count: 47\nanything: <\n  [type.googleapis.com/a/path/proto3_test.Nested]: <\n    bunny: \"Monty\"\n  >\n>\n"
    const M5_GOLDEN = "\n[type.googleapis.com/proto3_test.Nested]: <\n  bunny: \"Monty\"\n>\n"
    const M6_GOLDEN = "\nname: \"David\"\nresult_count: 47\nanything: <\n  [type.googleapis.com/proto2_test.MyMessage]: <\n    count: 47\n    name: \"David\"\n    [proto2_test.Ext.more]: <\n      data: \"foo\"\n    >\n    [proto2_test.Ext.text]: \"bar\"\n  >\n>\nmany_things: <\n  [type.googleapis.com/proto2_test.MyMessage]: <\n    count: 42\n    bikeshed: GREEN\n    rep_bytes: \"roboto\"\n    [proto2_test.Ext.more]: <\n      data: \"baz\"\n    >\n  >\n>\nmany_things: <\n  [type.googleapis.com/proto2_test.MyMessage]: <\n    count: 47\n    name: \"David\"\n    [proto2_test.Ext.more]: <\n      data: \"foo\"\n    >\n    [proto2_test.Ext.text]: \"bar\"\n  >\n>\n"
    return ([Golden]) { Golden { m: m1, t: strings::trim_space(M1_GOLDEN) + "\n", c: strings::trim_space(compact(M1_GOLDEN)) + " " }, Golden { m: m2, t: strings::trim_space(M2_GOLDEN) + "\n", c: strings::trim_space(compact(M2_GOLDEN)) + " " }, Golden { m: m3, t: strings::trim_space(M3_GOLDEN) + "\n", c: strings::trim_space(compact(M3_GOLDEN)) + " " }, Golden { m: m4, t: strings::trim_space(M4_GOLDEN) + "\n", c: strings::trim_space(compact(M4_GOLDEN)) + " " }, Golden { m: m5, t: strings::trim_space(M5_GOLDEN) + "\n", c: strings::trim_space(compact(M5_GOLDEN)) + " " }, Golden { m: m6, t: strings::trim_space(M6_GOLDEN) + "\n", c: strings::trim_space(compact(M6_GOLDEN)) + " " } }
}

export function test_marshal_golden(t: &testing::T) {
    for tt in golden_messages {
        t.run("", function(t_1: &testing::T) {
            {
                let (got, want) = (expanded_marshaler.text(tt.m), tt.t)
                if got != want {
                    t_1.errorf("message %v: got:\n%s\nwant:\n%s", tt.m, got, want)
                }
            }
            {
                let (got_1, want_1) = (expanded_compact_marshaler.text(tt.m), tt.c)
                if got_1 != want_1 {
                    t_1.errorf("message %v: got:\n`%s`\nwant:\n`%s`", tt.m, got_1, want_1)
                }
            }
        })
    }
}

export function test_unmarshal_golden(t: &testing::T) {
    for tt in golden_messages {
        t.run("", function(t_1: &testing::T) {
            let want = tt.m
            let got = proto::clone(tt.m)
            got.reset()
            {
                let err = proto::unmarshal_text(tt.t, got)
                if err != nil {
                    t_1.errorf("failed to unmarshal\n%s\nerror: %v", tt.t, err)
                }
            }
            if not any_equal(got, want) {
                t_1.errorf("message:\n%s\ngot:\n%s\nwant:\n%s", tt.t, got, want)
            }
            got.reset()
            {
                let err_1 = proto::unmarshal_text(tt.c, got)
                if err_1 != nil {
                    t_1.errorf("failed to unmarshal\n%s\nerror: %v", tt.c, err_1)
                }
            }
            if not any_equal(got, want) {
                t_1.errorf("message:\n%s\ngot:\n%s\nwant:\n%s", tt.c, got, want)
            }
        })
    }
}

export function test_marshal_unknown_any(t: &testing::T) {
    let m = &pb3::Message { anything: &anypb::AnyType { type_url: "foo", value: ("bar" as [byte]) } }
    let want = "anything: <\n  type_url: \"foo\"\n  value: \"bar\"\n>\n"
    let got = expanded_marshaler.text(m)
    if got != want {
        t.errorf("got:\n%s\nwant:\n%s", got, want)
    }
}

export function test_ambiguous_any(t: &testing::T) {
    let pb = &anypb::AnyType {}
    let err = proto::unmarshal_text("\n\ttype_url: \"ttt/proto3_test.Nested\"\n\tvalue: \"\\n\\x05Monty\"\n\t", pb)
    if err != nil {
        t.errorf("unexpected proto.UnmarshalText error: %v", err)
    }
}

export function test_unmarshal_overwrite_any(t: &testing::T) {
    let pb = &anypb::AnyType {}
    let err = proto::unmarshal_text("\n  [type.googleapis.com/a/path/proto3_test.Nested]: <\n    bunny: \"Monty\"\n  >\n  [type.googleapis.com/a/path/proto3_test.Nested]: <\n    bunny: \"Rabbit of Caerbannog\"\n  >\n\t", pb)
    let want = "line 7: Any message unpacked multiple times, or \"type_url\" already set"
    if err.error() != want {
        t.errorf("incorrect error:\ngot:  %v\nwant: %v", err.error(), want)
    }
}

export function test_unmarshal_any_mix_and_match(t: &testing::T) {
    let pb = &anypb::AnyType {}
    let err = proto::unmarshal_text("\n\tvalue: \"\\n\\x05Monty\"\n  [type.googleapis.com/a/path/proto3_test.Nested]: <\n    bunny: \"Rabbit of Caerbannog\"\n  >\n\t", pb)
    let want = "line 5: Any message unpacked multiple times, or \"value\" already set"
    if err.error() != want {
        t.errorf("incorrect error:\ngot:  %v\nwant: %v", err.error(), want)
    }
}

// textMessage implements the methods that allow it to marshal and unmarshal
// itself as text.
struct TextMessage {
}

export function (self_recv: &TextMessage).marshal_text() -> ([byte], Error) {
    return (("custom" as [byte]), nil)
}

export function (self_recv: &TextMessage).unmarshal_text(bytes_1: [byte]) -> Error {
    if (bytes_1 as string) != "custom" {
        return errors::new("expected 'custom'")
    }
    return nil
}

export function (self_recv: &TextMessage).reset() {
}

export function (self_recv: &TextMessage).string() -> string {
    return ""
}

export function (self_recv: &TextMessage).proto_message() {
}

function new_test_message() -> &pb2::MyMessage {
    let msg = &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("Dave"), quote: proto::string_val("\"I didn't want to go.\""), pet: ([string]) { "bunny", "kitty", "horsey" }, inner: &pb2::InnerMessage { host: proto::string_val("footrest.syd"), port: proto::int32_val(7001), connected: proto::bool_val(true) }, others: ([&pb2::OtherMessage]) { &pb2::OtherMessage { key: proto::int64_val(0xdeadbeef), value: ([byte]) { 1, 65, 7, 12 } }, &pb2::OtherMessage { weight: proto::float32_val(6.022), inner: &pb2::InnerMessage { host: proto::string_val("lesha.mtv"), port: proto::int32_val(8002) } } }, bikeshed: pb2::MY_MESSAGE_BLUE.enum(), somegroup: &pb2::MyMessage_SomeGroup { group_field: proto::int32_val(8) }, xxx_unrecognized: ([byte]) { (13 << 3) | 0, 4 } }
    let ext = &pb2::Ext { data: proto::string_val("Big gobs for big rats") }
    {
        let err = proto::set_extension(msg, pb2::e_ext_more, ext)
        if err != nil {
            panic(err)
        }
    }
    let greetings = ([string]) { "adg", "easy", "cow" }
    {
        let err_1 = proto::set_extension(msg, pb2::e_greeting, greetings)
        if err_1 != nil {
            panic(err_1)
        }
    }
    let (mutable b, err_2) = proto::marshal(&pb2::Ext { data: proto::string_val("3G skiing") })
    if err_2 != nil {
        panic(err_2)
    }
    b = proto::encode_varint((201 << 3) | proto::WIRE_BYTES).extend(b)
    proto::set_raw_extension(msg, 201, b)
    b = proto::encode_varint((202 << 3) | proto::WIRE_VARINT).appending(19)
    proto::set_raw_extension(msg, 202, b)
    return msg
}

const TEXT = "count: 42\nname: \"Dave\"\nquote: \"\\\"I didn't want to go.\\\"\"\npet: \"bunny\"\npet: \"kitty\"\npet: \"horsey\"\ninner: <\n  host: \"footrest.syd\"\n  port: 7001\n  connected: true\n>\nothers: <\n  key: 3735928559\n  value: \"\\001A\\007\\014\"\n>\nothers: <\n  weight: 6.022\n  inner: <\n    host: \"lesha.mtv\"\n    port: 8002\n  >\n>\nbikeshed: BLUE\nSomeGroup {\n  group_field: 8\n}\n/* 18 unknown bytes */\n13: 4\n201: \"\\t3G skiing\"\n202: 19\n[proto2_test.Ext.more]: <\n  data: \"Big gobs for big rats\"\n>\n[proto2_test.greeting]: \"adg\"\n[proto2_test.greeting]: \"easy\"\n[proto2_test.greeting]: \"cow\"\n"

export function test_marshal_text(t: &testing::T) {
    let buf = &bytes::Buffer {}
    {
        let err = proto::marshal_text(buf, new_test_message())
        if err != nil {
            t.fatalf("proto.MarshalText: %v", err)
        }
    }
    let got = buf.string()
    {
        let diff = cmp::diff(TEXT, got)
        if got != TEXT {
            t.errorf("diff (-want +got):\n%v\n\ngot:\n%v\n\nwant:\n%v", diff, got, TEXT)
        }
    }
}

export function test_marshal_text_custom_message(t: &testing::T) {
    let buf = &bytes::Buffer {}
    {
        let err = proto::marshal_text(buf, &TextMessage {})
        if err != nil {
            t.fatalf("proto.MarshalText: %v", err)
        }
    }
    let got = buf.string()
    if got != "custom" {
        t.errorf("got:\n%v\n\nwant:\n%v", got, "custom")
    }
}

export function test_marshal_text_nil(t: &testing::T) {
    let want = "<nil>"
    let tests = ([proto::Message]) { nil, (nil as (&pb2::MyMessage)) }
    for (i, test) in tests {
        let buf = &bytes::Buffer {}
        {
            let err = proto::marshal_text(buf, test)
            if err != nil {
                t.fatal(err)
            }
        }
        {
            let got = buf.string()
            if got != want {
                t.errorf("%d: got %q want %q", i, got, want)
            }
        }
    }
}

export function test_marshal_text_unknown_enum(t: &testing::T) {
    let m = &pb2::MyMessage { bikeshed: (3 as pb2::MyMessage_Color).enum() }
    let got = m.string()
    const WANT = "bikeshed:3 "
    if got != WANT {
        t.errorf("\n got %q\nwant %q", got, WANT)
    }
}

export function test_text_oneof(t: &testing::T) {
    let tests = ([struct { m: proto::Message, want: string }]) { struct { m: proto::Message, want: string } { m: &pb2::Communique {}, want: "" }, struct { m: proto::Message, want: string } { m: &pb2::Communique { union: &pb2::Communique_Number { number: 4 } }, want: "number:4" }, struct { m: proto::Message, want: string } { m: &pb2::Communique { union: &pb2::Communique_Msg { msg: &pb2::Strings { string_field: proto::string_val("why hello!") } } }, want: "msg:<string_field:\"why hello!\" >" }, struct { m: proto::Message, want: string } { m: &pb2::Communique { union: &pb2::Communique_Msg { msg: nil } }, want: "msg:<>" } }
    for test in tests {
        let got = strings::trim_space(test.m.string())
        if got != test.want {
            t.errorf("got:\n%s\n\nwant:\n%s", got, test.want)
        }
    }
}

function compact(src: string) -> string {
    let mutable dst = ([byte])::with_length(src.length())
    let (mutable space, mutable comment) = (false, false)
    let mutable j = 0
    {
        let mutable i = 0
        while i < src.length() {
            if strings::has_prefix(src[i..], "/*") {
                comment = true
                i += 1
                i += 1
                continue
            }
            if comment and strings::has_prefix(src[i..], "*/") {
                comment = false
                i += 1
                i += 1
                continue
            }
            if comment {
                i += 1
                continue
            }
            let c = src[i]
            if (c == ' ') or (c == '\n') {
                space = true
                i += 1
                continue
            }
            if (j > 0) and ((dst[j - 1] == ':') or (dst[j - 1] == '<') or (dst[j - 1] == '{')) {
                space = false
            }
            if c == '{' {
                space = false
            }
            if space {
                dst[j] = ' '
                j += 1
                space = false
            }
            dst[j] = c
            j += 1
            i += 1
        }
    }
    if space {
        dst[j] = ' '
        j += 1
    }
    return (dst[0..<j] as string)
}

export function test_compact_text(t: &testing::T) {
    let got = proto::compact_text_string(new_test_message())
    if got != compact(TEXT) {
        t.errorf("got:\n%v\n\nwant:\n%v", got, compact(TEXT))
    }
}

export function test_string_escaping(t: &testing::T) {
    let test_cases = ([struct { in: &pb2::Strings, out: string }]) { struct { in: &pb2::Strings, out: string } { in: &pb2::Strings { string_field: proto::string_val("\"A string with ' characters \n and \r newlines and \t tabs and \001 slashes \\ and  multiple   spaces") }, out: "string_field: \"\\\"A string with ' characters \\n and \\r newlines and \\t tabs and \\001 slashes \\\\ and  multiple   spaces\"\n" }, struct { in: &pb2::Strings, out: string } { in: &pb2::Strings { string_field: proto::string_val("\350\260\267\346\255\214") }, out: "string_field: \"\\350\\260\\267\\346\\255\\214\"\n" }, struct { in: &pb2::Strings, out: string } { in: &pb2::Strings { string_field: proto::string_val("\x00\x01\xff\x81") }, out: "string_field: \"\\000\\001\\377\\201\"" + "\n" } }
    for tc in test_cases {
        t.run("", function(t_1: &testing::T) {
            let buf: bytes::Buffer = bytes::Buffer {}
            {
                let err = proto::marshal_text(&buf, tc.in)
                if err != nil {
                    t_1.fatalf("proto.MarsalText error: %v", err)
                }
            }
            let got = buf.string()
            if got != tc.out {
                t_1.fatalf("want:\n%s\n\nwant:\n%s", got, tc.out)
            }
            let pb = &pb2::Strings {}
            {
                let err_1 = proto::unmarshal_text(got, pb)
                if err_1 != nil {
                    t_1.fatalf("proto.UnmarshalText error: %v", err_1)
                }
            }
            if not proto::equal(pb, tc.in) {
                t_1.fatalf("proto.Equal mismatch:\ngot:\n%v\n\nwant:\n%v", pb, tc.in)
            }
        })
    }
}

// A limitedWriter accepts some output before it fails.
// This is a proxy for something like a nearly-full or imminently-failing disk,
// or a network connection that is about to die.
struct LimitedWriter {
    b: bytes::Buffer,
    limit: integer,
}

let out_of_space = errors::new("proto: insufficient space")

export function (w: &LimitedWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    let avail = w.limit - w.b.len()
    if avail <= 0 {
        return (0, out_of_space)
    }
    if p.length() <= avail {
        return w.b.write(p)
    }
    (n, _) = w.b.write(p[..<avail])
    return (n, out_of_space)
}

export function test_marshal_text_failing(t: &testing::T) {
    {
        let mutable lim = 0
        while lim < TEXT.length() {
            let mutable buf = &LimitedWriter {}
            buf.limit = lim
            let err = proto::marshal_text(buf, new_test_message())
            if err != out_of_space {
                t.errorf("error mismatch: got %v, want %v", err, out_of_space)
            }
            let got = buf.b.string()
            let want = TEXT[..<buf.limit]
            if got != want {
                t.errorf("text mismatch:\n\ngot:\n%v\n\nwant:\n%v", got, want)
            }
            lim += 1
        }
    }
}

export function test_floats(t: &testing::T) {
    let tests = ([struct { f: float, want: string }]) { struct { f: float, want: string } { f: 0, want: "0" }, struct { f: float, want: string } { f: 4.7, want: "4.7" }, struct { f: float, want: string } { f: math::inf(1), want: "inf" }, struct { f: float, want: string } { f: math::inf(-1), want: "-inf" }, struct { f: float, want: string } { f: math::nan(), want: "nan" } }
    for test in tests {
        let msg = &pb2::FloatingPoint { f: &test.f }
        let got = strings::trim_space(msg.string())
        let want = "f:" + test.want
        if got != want {
            t.errorf("f=%f: got %q, want %q", test.f, got, want)
        }
    }
}

export function test_repeated_nil_text(t: &testing::T) {
    let m = &pb2::MessageList { message: ([&pb2::MessageList_Message]) { nil, &pb2::MessageList_Message { name: proto::string_val("Horse") }, nil } }
    let want = "Message {\n}\nMessage {\n  name: \"Horse\"\n}\nMessage {\n}\n"
    {
        let got = proto::marshal_text_string(m)
        if got != want {
            t.errorf("got:\n%s\n\nwant:\n%s", got, want)
        }
    }
}

export function test_proto3_text(t: &testing::T) {
    let tests = ([struct { m: proto::Message, want: string }]) { struct { m: proto::Message, want: string } { m: &pb3::Message {}, want: "" }, struct { m: proto::Message, want: string } { m: &pb3::Message { data: ([byte])::with_length(0) }, want: "" }, struct { m: proto::Message, want: string } { m: &pb3::Message { name: "Rob", height_in_cm: 175 }, want: "name:\"Rob\" height_in_cm:175" }, struct { m: proto::Message, want: string } { m: &pb2::MessageWithMap {}, want: "" }, struct { m: proto::Message, want: string } { m: &pb2::MessageWithMap { name_mapping: ({int32: string}) { -1: "Negatory", 7: "Lucky", 1234: "Feist", 6345789: "Otis" } }, want: "name_mapping:<key:-1 value:\"Negatory\" > " + "name_mapping:<key:7 value:\"Lucky\" > " + "name_mapping:<key:1234 value:\"Feist\" > " + "name_mapping:<key:6345789 value:\"Otis\" >" }, struct { m: proto::Message, want: string } { m: &pb2::MessageWithMap { msg_mapping: ({int64: &pb2::FloatingPoint}) { 7: nil } }, want: "msg_mapping:<key:7 value:<> >" } }
    for test in tests {
        let got = strings::trim_space(test.m.string())
        if got != test.want {
            t.errorf("got:\n%s\n\nwant:\n%s", got, test.want)
        }
    }
}

export function test_racy_marshal(t: &testing::T) {
    let any_1 = &pb2::MyMessage { count: proto::int32_val(47), name: proto::string_val("David") }
    proto::set_extension(any_1, pb2::e_ext_text, proto::string_val("bar"))
    let (b, mutable err) = proto::marshal(any_1)
    if err != nil {
        panic(err)
    }
    let m = &pb3::Message { name: "David", result_count: 47, anything: &anypb::AnyType { type_url: "type.googleapis.com/" + proto::message_name(any_1), value: b } }
    let want_text = proto::marshal_text_string(m)
    let (want_bytes, _tmp) = proto::marshal(m)
    err = _tmp
    if err != nil {
        t.fatalf("proto.Marshal error: %v", err)
    }
    let wg: sync::WaitGroup = sync::WaitGroup {}
    defer wg.wait()
    wg.add(20)
    {
        let mutable i = 0
        while i < 10 {
            concurrently { function() {
                defer wg.done()
                let got = proto::marshal_text_string(m)
                if got != want_text {
                    t.errorf("proto.MarshalTextString = %q, want %q", got, want_text)
                }
            }() }
            concurrently { function() {
                defer wg.done()
                let (got_1, err_1) = proto::marshal(m)
                if not bytes::equal(got_1, want_bytes) or (err_1 != nil) {
                    t.errorf("proto.Marshal = (%x, %v), want (%x, nil)", got_1, err_1, want_bytes)
                }
            }() }
            i += 1
        }
    }
}

export struct UnmarshalTextTest {
    in: string,
    err: string,
    out: &pb2::MyMessage,
}

function build_ext_struct_test(text: string) -> UnmarshalTextTest {
    let msg = &pb2::MyMessage { count: proto::int32_val(42) }
    proto::set_extension(msg, pb2::e_ext_more, &pb2::Ext { data: proto::string_val("Hello, world!") })
    return UnmarshalTextTest { in: text, out: msg }
}

function build_ext_data_test(text: string) -> UnmarshalTextTest {
    let msg = &pb2::MyMessage { count: proto::int32_val(42) }
    proto::set_extension(msg, pb2::e_ext_text, proto::string_val("Hello, world!"))
    proto::set_extension(msg, pb2::e_ext_number, proto::int32_val(1729))
    return UnmarshalTextTest { in: text, out: msg }
}

function build_ext_rep_string_test(text: string) -> UnmarshalTextTest {
    let msg = &pb2::MyMessage { count: proto::int32_val(42) }
    {
        let err = proto::set_extension(msg, pb2::e_greeting, ([string]) { "bula", "hola" })
        if err != nil {
            panic(err)
        }
    }
    return UnmarshalTextTest { in: text, out: msg }
}

let unmarshal_text_tests = ([UnmarshalTextTest]) { UnmarshalTextTest { in: " count:42\n  name:\"Dave\" ", out: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("Dave") } }, UnmarshalTextTest { in: "count:42 name:\"\"", out: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("") } }, UnmarshalTextTest { in: "count:42 name: \"My name is \"" + "\n" + "\"elsewhere\"", out: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("My name is elsewhere") } }, UnmarshalTextTest { in: "count:42 name: 'My name is '\n'elsewhere'", out: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("My name is elsewhere") } }, UnmarshalTextTest { in: "count:42 name: 'My name is '\n\"elsewhere\"", out: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("My name is elsewhere") } }, UnmarshalTextTest { in: "count:42 name: \"My name is \"\n'elsewhere'", out: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("My name is elsewhere") } }, UnmarshalTextTest { in: "count:42 name: \"HOLIDAY - New Year\\'s Day\"", out: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("HOLIDAY - New Year's Day") } }, UnmarshalTextTest { in: "count:42 name: 'Roger \"The Ramster\" Ramjet'", out: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("Roger \"The Ramster\" Ramjet") } }, UnmarshalTextTest { in: "count:42 name: " + "\"\\\"A string with \\' characters \\n and \\r newlines and \\t tabs and \\001 slashes \\\\ and  multiple   spaces\"", out: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("\"A string with ' characters \n and \r newlines and \t tabs and \001 slashes \\ and  multiple   spaces") } }, UnmarshalTextTest { in: "count:42 name: \"\\\\'xyz\"", out: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("\\'xyz") } }, UnmarshalTextTest { in: "count:42 name: '\303\277\302\201\x00\xAB\xCD\xEF'", out: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("\303\277\302\201\x00\xAB\xCD\xEF") } }, UnmarshalTextTest { in: "count: 42 name: \"\\u0047\\U00000047\\uffff\\U0010ffff\"", out: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("GG\uffff\U0010ffff") } }, UnmarshalTextTest { in: "inner: < host: \"\\0\" >" + "\n", err: "line 1.15: invalid quoted string \"\\0\": \\0 requires 2 following digits" }, UnmarshalTextTest { in: "count: 42 name: \"\\u000\"", err: "line 1.16: invalid quoted string \"\\u000\": \\u requires 4 following digits" }, UnmarshalTextTest { in: "count: 42 name: \"\\U0000000\"", err: "line 1.16: invalid quoted string \"\\U0000000\": \\U requires 8 following digits" }, UnmarshalTextTest { in: "count: 42 name: \"\\xxx\"", err: "line 1.16: invalid quoted string \"\\xxx\": \\xxx contains non-hexadecimal digits" }, UnmarshalTextTest { in: "count: 1 others { key: 123456789012345678901 }", err: "line 1.23: invalid int64: 123456789012345678901" }, UnmarshalTextTest { in: "count: 1234567890123", err: "line 1.7: invalid int32: 1234567890123" }, UnmarshalTextTest { in: "count: 0x2beef", out: &pb2::MyMessage { count: proto::int32_val(0x2beef) } }, UnmarshalTextTest { in: "count: 024601", out: &pb2::MyMessage { count: proto::int32_val(024601) } }, UnmarshalTextTest { in: "count: 4 others:< weight: 17.0f >", out: &pb2::MyMessage { count: proto::int32_val(4), others: ([&pb2::OtherMessage]) { &pb2::OtherMessage { weight: proto::float32_val(17) } } } }, UnmarshalTextTest { in: "count: 4 bigfloat: inf", out: &pb2::MyMessage { count: proto::int32_val(4), bigfloat: proto::float64_val(math::inf(1)) } }, UnmarshalTextTest { in: "count: 4 bigfloat: -inf", out: &pb2::MyMessage { count: proto::int32_val(4), bigfloat: proto::float64_val(math::inf(-1)) } }, UnmarshalTextTest { in: "others:< weight: 12345678901234567890123456789012345678901234567890 >", err: "line 1.17: invalid float: 12345678901234567890123456789012345678901234567890" }, UnmarshalTextTest { in: "inner: < host: 12 >" + "\n", err: "line 1.15: invalid string: 12" }, UnmarshalTextTest { in: "count: \"12\"", err: "line 1.7: invalid int32: \"12\"" }, UnmarshalTextTest { in: "others:< weight: \"17.4\" >", err: "line 1.17: invalid float: \"17.4\"" }, UnmarshalTextTest { in: "[", err: "line 1.0: unclosed type_url or extension name" }, UnmarshalTextTest { in: "count:42 bikeshed: BLUE", out: &pb2::MyMessage { count: proto::int32_val(42), bikeshed: pb2::MY_MESSAGE_BLUE.enum() } }, UnmarshalTextTest { in: "count:42 pet: \"horsey\" pet:\"bunny\"", out: &pb2::MyMessage { count: proto::int32_val(42), pet: ([string]) { "horsey", "bunny" } } }, UnmarshalTextTest { in: "count:42 pet: [\"horsey\", \"bunny\"]", out: &pb2::MyMessage { count: proto::int32_val(42), pet: ([string]) { "horsey", "bunny" } } }, UnmarshalTextTest { in: "count:42 others:{} others{} others:<> others:{}", out: &pb2::MyMessage { count: proto::int32_val(42), others: ([&pb2::OtherMessage]) { &pb2::OtherMessage {}, &pb2::OtherMessage {}, &pb2::OtherMessage {}, &pb2::OtherMessage {} } } }, UnmarshalTextTest { in: "count:42 inner < host: \"cauchy.syd\" >", out: &pb2::MyMessage { count: proto::int32_val(42), inner: &pb2::InnerMessage { host: proto::string_val("cauchy.syd") } } }, UnmarshalTextTest { in: "name \"Dave\"", err: "line 1.5: expected ':', found \"\\\"Dave\\\"\"" }, UnmarshalTextTest { in: "count 42", err: "line 1.6: expected ':', found \"42\"" }, UnmarshalTextTest { in: "name: \"Pawel\"", err: "required field proto2_test.MyMessage.count not set", out: &pb2::MyMessage { name: proto::string_val("Pawel") } }, UnmarshalTextTest { in: "count: 42 we_must_go_deeper < leo_finally_won_an_oscar <> >", err: "required field proto2_test.InnerMessage.host not set", out: &pb2::MyMessage { count: proto::int32_val(42), we_must_go_deeper: &pb2::RequiredInnerMessage { leo_finally_won_an_oscar: &pb2::InnerMessage {} } } }, UnmarshalTextTest { in: "name: \"Rob\" name: \"Russ\"", err: "line 1.12: non-repeated field \"name\" was repeated" }, UnmarshalTextTest { in: "count: 17 SomeGroup { group_field: 12 }", out: &pb2::MyMessage { count: proto::int32_val(17), somegroup: &pb2::MyMessage_SomeGroup { group_field: proto::int32_val(12) } } }, UnmarshalTextTest { in: "count:3;name:\"Calvin\"", out: &pb2::MyMessage { count: proto::int32_val(3), name: proto::string_val("Calvin") } }, UnmarshalTextTest { in: "count:4,name:\"Ezekiel\"", out: &pb2::MyMessage { count: proto::int32_val(4), name: proto::string_val("Ezekiel") } }, UnmarshalTextTest { in: "count:42 inner { host: \"example.com\" connected: false }", out: &pb2::MyMessage { count: proto::int32_val(42), inner: &pb2::InnerMessage { host: proto::string_val("example.com"), connected: proto::bool_val(false) } } }, UnmarshalTextTest { in: "count:42 inner { host: \"example.com\" connected: true }", out: &pb2::MyMessage { count: proto::int32_val(42), inner: &pb2::InnerMessage { host: proto::string_val("example.com"), connected: proto::bool_val(true) } } }, UnmarshalTextTest { in: "count:42 inner { host: \"example.com\" connected: 0 }", out: &pb2::MyMessage { count: proto::int32_val(42), inner: &pb2::InnerMessage { host: proto::string_val("example.com"), connected: proto::bool_val(false) } } }, UnmarshalTextTest { in: "count:42 inner { host: \"example.com\" connected: 1 }", out: &pb2::MyMessage { count: proto::int32_val(42), inner: &pb2::InnerMessage { host: proto::string_val("example.com"), connected: proto::bool_val(true) } } }, UnmarshalTextTest { in: "count:42 inner { host: \"example.com\" connected: f }", out: &pb2::MyMessage { count: proto::int32_val(42), inner: &pb2::InnerMessage { host: proto::string_val("example.com"), connected: proto::bool_val(false) } } }, UnmarshalTextTest { in: "count:42 inner { host: \"example.com\" connected: t }", out: &pb2::MyMessage { count: proto::int32_val(42), inner: &pb2::InnerMessage { host: proto::string_val("example.com"), connected: proto::bool_val(true) } } }, UnmarshalTextTest { in: "count:42 inner { host: \"example.com\" connected: False }", out: &pb2::MyMessage { count: proto::int32_val(42), inner: &pb2::InnerMessage { host: proto::string_val("example.com"), connected: proto::bool_val(false) } } }, UnmarshalTextTest { in: "count:42 inner { host: \"example.com\" connected: True }", out: &pb2::MyMessage { count: proto::int32_val(42), inner: &pb2::InnerMessage { host: proto::string_val("example.com"), connected: proto::bool_val(true) } } }, build_ext_struct_test("count: 42 [proto2_test.Ext.more]:<data:\"Hello, world!\" >"), build_ext_struct_test("count: 42 [proto2_test.Ext.more] {data:\"Hello, world!\"}"), build_ext_data_test("count: 42 [proto2_test.Ext.text]:\"Hello, world!\" [proto2_test.Ext.number]:1729"), build_ext_rep_string_test("count: 42 [proto2_test.greeting]:\"bula\" [proto2_test.greeting]:\"hola\""), UnmarshalTextTest { in: "[proto2_test.complex]:<>", err: "line 1.20: extension field \"proto2_test.complex\" does not extend message \"proto2_test.MyMessage\"" }, UnmarshalTextTest { in: "count:42  # Meaning\n" + "name:\"Dave\" " + "quote:\"\\\"I didn't want to go.\\\"\" " + "pet:\"bunny\" " + "pet:\"kitty\" " + "pet:\"horsey\" " + "inner:<" + "  host:\"footrest.syd\" " + "  port:7001 " + "  connected:true " + "> " + "others:<" + "  key:3735928559 " + "  value:\"\\x01A\\a\\f\" " + "> " + "others:<" + "  weight:58.9  # Atomic weight of Co\n" + "  inner:<" + "    host:\"lesha.mtv\" " + "    port:8002 " + "  >" + ">", out: &pb2::MyMessage { count: proto::int32_val(42), name: proto::string_val("Dave"), quote: proto::string_val("\"I didn't want to go.\""), pet: ([string]) { "bunny", "kitty", "horsey" }, inner: &pb2::InnerMessage { host: proto::string_val("footrest.syd"), port: proto::int32_val(7001), connected: proto::bool_val(true) }, others: ([&pb2::OtherMessage]) { &pb2::OtherMessage { key: proto::int64_val(3735928559), value: ([byte]) { 0x1, 'A', '\a', '\f' } }, &pb2::OtherMessage { weight: proto::float32_val(58.9), inner: &pb2::InnerMessage { host: proto::string_val("lesha.mtv"), port: proto::int32_val(8002) } } } } } }

export function test_unmarshal_text(t: &testing::T) {
    for test in unmarshal_text_tests {
        t.run("", function(t_1: &testing::T) {
            let pb = &pb2::MyMessage {}
            let err = proto::unmarshal_text(test.in, pb)
            if test.err == "" {
                if err != nil {
                    t_1.errorf("proto.UnmarshalText error: %v", err)
                } else if not proto::equal(pb, test.out) {
                    t_1.errorf("proto.Equal mismatch:\ngot:  %v\nwant: %v", pb, test.out)
                }
            } else {
                if err == nil {
                    t_1.errorf("proto.UnmarshalText: got nil error, want %v", test.err)
                } else if not strings::contains(err.error(), test.err) {
                    t_1.errorf("proto.UnmarshalText error mismatch:\ngot:  %v\nwant: %v", err.error(), test.err)
                } else {
                    {
                        let (_, ok) = try_as<&proto::RequiredNotSetError>(err)
                        if ok and (test.out != nil) and not proto::equal(pb, test.out) {
                            t_1.errorf("proto.Equal mismatch:\ngot  %v\nwant: %v", pb, test.out)
                        }
                    }
                }
            }
        })
    }
}

export function test_unmarshal_text_custom_message(t: &testing::T) {
    let msg = &TextMessage {}
    {
        let err = proto::unmarshal_text("custom", msg)
        if err != nil {
            t.errorf("proto.UnmarshalText error: %v", err)
        }
    }
    {
        let err_1 = proto::unmarshal_text("not custom", msg)
        if err_1 == nil {
            t.errorf("proto.UnmarshalText: got nil error, want non-nil")
        }
    }
}

// Regression test; this caused a panic.
export function test_repeated_enum(t: &testing::T) {
    let pb = &pb2::RepeatedEnum {}
    {
        let err = proto::unmarshal_text("color: RED", pb)
        if err != nil {
            t.fatal(err)
        }
    }
    let exp = &pb2::RepeatedEnum { color: ([pb2::RepeatedEnum_Color]) { pb2::REPEATED_ENUM_RED } }
    if not proto::equal(pb, exp) {
        t.errorf("proto.Equal mismatch:\ngot:  %v\nwant %v", pb, exp)
    }
}

export function test_proto3_text_parsing(t: &testing::T) {
    let m = &pb3::Message {}
    const IN = "name: \"Wallace\" true_scotsman: true"
    let want = &pb3::Message { name: "Wallace", true_scotsman: true }
    {
        let err = proto::unmarshal_text(IN, m)
        if err != nil {
            t.fatal(err)
        }
    }
    if not proto::equal(m, want) {
        t.errorf("proto.Equal mismatch:\ngot:  %v\nwant %v", m, want)
    }
}

export function test_map_parsing(t: &testing::T) {
    let m = &pb2::MessageWithMap {}
    const IN = "name_mapping:<key:1234 value:\"Feist\"> name_mapping:<key:1 value:\"Beatles\">" + "msg_mapping:<key:-4, value:<f: 2.0>,>" + "msg_mapping<key:-2 value<f: 4.0>>" + "msg_mapping:<value:<f: 5.0>>" + "byte_mapping:<key:true value:\"so be it\">" + "byte_mapping:<>"
    let want = &pb2::MessageWithMap { name_mapping: ({int32: string}) { 1: "Beatles", 1234: "Feist" }, msg_mapping: ({int64: &pb2::FloatingPoint}) { -4: &pb2::FloatingPoint { f: proto::float64_val(2.0) }, -2: &pb2::FloatingPoint { f: proto::float64_val(4.0) }, 0: &pb2::FloatingPoint { f: proto::float64_val(5.0) } }, byte_mapping: ({boolean: [byte]}) { false: nil, true: ("so be it" as [byte]) } }
    {
        let err = proto::unmarshal_text(IN, m)
        if err != nil {
            t.fatal(err)
        }
    }
    if not proto::equal(m, want) {
        t.errorf("proto.Equal mismatch:\ngot:  %v\nwant %v", m, want)
    }
}

export function test_oneof_parsing(t: &testing::T) {
    const IN = "name:\"Shrek\""
    let mutable m = &pb2::Communique {}
    let want = &pb2::Communique { union: &pb2::Communique_Name { name: "Shrek" } }
    {
        let err = proto::unmarshal_text(IN, m)
        if err != nil {
            t.fatal(err)
        }
    }
    if not proto::equal(m, want) {
        t.errorf("\n got %v\nwant %v", m, want)
    }
    const IN_OVERWRITE = "name:\"Shrek\" number:42"
    m = &pb2::Communique {}
    let test_err = "line 1.13: field 'number' would overwrite already parsed oneof 'union'"
    {
        let err_1 = proto::unmarshal_text(IN_OVERWRITE, m)
        if err_1 == nil {
            t.errorf("proto.UnmarshalText: got nil error, want %v", test_err)
        } else if err_1.error() != test_err {
            t.errorf("error mismatch:\ngot:  %v\nwant: %v", err_1.error(), test_err)
        }
    }
}
