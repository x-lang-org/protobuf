// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module jsonpb

import bytes
import compress.gzip
import encoding.json
import io
import math
import reflect
import strings
import testing
import "github.com/golang/protobuf/proto"
import "github.com/golang/protobuf/ptypes"
import "github.com/golang/protobuf/internal/testprotos/jsonpb_proto" as pb2
import "github.com/golang/protobuf/internal/testprotos/proto3_proto" as pb3
import "github.com/golang/protobuf/protoc-gen-go/descriptor" as descpb
import "github.com/golang/protobuf/ptypes/any" as anypb
import "github.com/golang/protobuf/ptypes/duration" as durpb
import "github.com/golang/protobuf/ptypes/struct" as stpb
import "github.com/golang/protobuf/ptypes/timestamp" as tspb
import "github.com/golang/protobuf/ptypes/wrappers" as wpb

let marshaler = Marshaler {}
let marshaler_all_options = Marshaler { indent: "  " }
let simple_object = &pb2::Simple { o_int32: proto::int32_val(-32), o_int32_str: proto::int32_val(-32), o_int64: proto::int64_val(-6400000000), o_int64_str: proto::int64_val(-6400000000), o_uint32: proto::uint32_val(32), o_uint32_str: proto::uint32_val(32), o_uint64: proto::uint64_val(6400000000), o_uint64_str: proto::uint64_val(6400000000), o_sint32: proto::int32_val(-13), o_sint32_str: proto::int32_val(-13), o_sint64: proto::int64_val(-2600000000), o_sint64_str: proto::int64_val(-2600000000), o_float: proto::float32_val(3.14), o_float_str: proto::float32_val(3.14), o_double: proto::float64_val(6.02214179e23), o_double_str: proto::float64_val(6.02214179e23), o_bool: proto::bool_val(true), o_string: proto::string_val("hello \"there\""), o_bytes: ("beep boop" as [byte]) }
let simple_object_input_json = "{" + "\"oBool\":true," + "\"oInt32\":-32," + "\"oInt32Str\":\"-32\"," + "\"oInt64\":-6400000000," + "\"oInt64Str\":\"-6400000000\"," + "\"oUint32\":32," + "\"oUint32Str\":\"32\"," + "\"oUint64\":6400000000," + "\"oUint64Str\":\"6400000000\"," + "\"oSint32\":-13," + "\"oSint32Str\":\"-13\"," + "\"oSint64\":-2600000000," + "\"oSint64Str\":\"-2600000000\"," + "\"oFloat\":3.14," + "\"oFloatStr\":\"3.14\"," + "\"oDouble\":6.02214179e+23," + "\"oDoubleStr\":\"6.02214179e+23\"," + "\"oString\":\"hello \\\"there\\\"\"," + "\"oBytes\":\"YmVlcCBib29w\"" + "}"
let simple_object_output_json = "{" + "\"oBool\":true," + "\"oInt32\":-32," + "\"oInt32Str\":-32," + "\"oInt64\":\"-6400000000\"," + "\"oInt64Str\":\"-6400000000\"," + "\"oUint32\":32," + "\"oUint32Str\":32," + "\"oUint64\":\"6400000000\"," + "\"oUint64Str\":\"6400000000\"," + "\"oSint32\":-13," + "\"oSint32Str\":-13," + "\"oSint64\":\"-2600000000\"," + "\"oSint64Str\":\"-2600000000\"," + "\"oFloat\":3.14," + "\"oFloatStr\":3.14," + "\"oDouble\":6.02214179e+23," + "\"oDoubleStr\":6.02214179e+23," + "\"oString\":\"hello \\\"there\\\"\"," + "\"oBytes\":\"YmVlcCBib29w\"" + "}"
let simple_object_input_pretty_json = "{\n  \"oBool\": true,\n  \"oInt32\": -32,\n  \"oInt32Str\": \"-32\",\n  \"oInt64\": -6400000000,\n  \"oInt64Str\": \"-6400000000\",\n  \"oUint32\": 32,\n  \"oUint32Str\": \"32\",\n  \"oUint64\": 6400000000,\n  \"oUint64Str\": \"6400000000\",\n  \"oSint32\": -13,\n  \"oSint32Str\": \"-13\",\n  \"oSint64\": -2600000000,\n  \"oSint64Str\": \"-2600000000\",\n  \"oFloat\": 3.14,\n  \"oFloatStr\": \"3.14\",\n  \"oDouble\": 6.02214179e+23,\n  \"oDoubleStr\": \"6.02214179e+23\",\n  \"oString\": \"hello \\\"there\\\"\",\n  \"oBytes\": \"YmVlcCBib29w\"\n}"
let simple_object_output_pretty_json = "{\n  \"oBool\": true,\n  \"oInt32\": -32,\n  \"oInt32Str\": -32,\n  \"oInt64\": \"-6400000000\",\n  \"oInt64Str\": \"-6400000000\",\n  \"oUint32\": 32,\n  \"oUint32Str\": 32,\n  \"oUint64\": \"6400000000\",\n  \"oUint64Str\": \"6400000000\",\n  \"oSint32\": -13,\n  \"oSint32Str\": -13,\n  \"oSint64\": \"-2600000000\",\n  \"oSint64Str\": \"-2600000000\",\n  \"oFloat\": 3.14,\n  \"oFloatStr\": 3.14,\n  \"oDouble\": 6.02214179e+23,\n  \"oDoubleStr\": 6.02214179e+23,\n  \"oString\": \"hello \\\"there\\\"\",\n  \"oBytes\": \"YmVlcCBib29w\"\n}"
let repeats_object = &pb2::Repeats { r_bool: ([boolean]) { true, false, true }, r_int32: ([int32]) { -3, -4, -5 }, r_int64: ([int64]) { -123456789, -987654321 }, r_uint32: ([uint32]) { 1, 2, 3 }, r_uint64: ([uint64]) { 6789012345, 3456789012 }, r_sint32: ([int32]) { -1, -2, -3 }, r_sint64: ([int64]) { -6789012345, -3456789012 }, r_float: ([float32]) { 3.14, 6.28 }, r_double: ([float]) { 299792458 * 1e20, 6.62606957e-34 }, r_string: ([string]) { "happy", "days" }, r_bytes: ([[byte]]) { ("skittles" as [byte]), ("m&m's" as [byte]) } }
let repeats_object_json = "{" + "\"rBool\":[true,false,true]," + "\"rInt32\":[-3,-4,-5]," + "\"rInt64\":[\"-123456789\",\"-987654321\"]," + "\"rUint32\":[1,2,3]," + "\"rUint64\":[\"6789012345\",\"3456789012\"]," + "\"rSint32\":[-1,-2,-3]," + "\"rSint64\":[\"-6789012345\",\"-3456789012\"]," + "\"rFloat\":[3.14,6.28]," + "\"rDouble\":[2.99792458e+28,6.62606957e-34]," + "\"rString\":[\"happy\",\"days\"]," + "\"rBytes\":[\"c2tpdHRsZXM=\",\"bSZtJ3M=\"]" + "}"
let repeats_object_pretty_json = "{\n  \"rBool\": [\n    true,\n    false,\n    true\n  ],\n  \"rInt32\": [\n    -3,\n    -4,\n    -5\n  ],\n  \"rInt64\": [\n    \"-123456789\",\n    \"-987654321\"\n  ],\n  \"rUint32\": [\n    1,\n    2,\n    3\n  ],\n  \"rUint64\": [\n    \"6789012345\",\n    \"3456789012\"\n  ],\n  \"rSint32\": [\n    -1,\n    -2,\n    -3\n  ],\n  \"rSint64\": [\n    \"-6789012345\",\n    \"-3456789012\"\n  ],\n  \"rFloat\": [\n    3.14,\n    6.28\n  ],\n  \"rDouble\": [\n    2.99792458e+28,\n    6.62606957e-34\n  ],\n  \"rString\": [\n    \"happy\",\n    \"days\"\n  ],\n  \"rBytes\": [\n    \"c2tpdHRsZXM=\",\n    \"bSZtJ3M=\"\n  ]\n}"
let inner_simple = &pb2::Simple { o_int32: proto::int32_val(-32) }
let inner_simple2 = &pb2::Simple { o_int64: proto::int64_val(25) }
let inner_repeats = &pb2::Repeats { r_string: ([string]) { "roses", "red" } }
let inner_repeats2 = &pb2::Repeats { r_string: ([string]) { "violets", "blue" } }
let complex_object = &pb2::Widget { color: pb2::WIDGET_GREEN.enum(), r_color: ([pb2::Widget_Color]) { pb2::WIDGET_RED, pb2::WIDGET_GREEN, pb2::WIDGET_BLUE }, simple: inner_simple, r_simple: ([&pb2::Simple]) { inner_simple, inner_simple2 }, repeats: inner_repeats, r_repeats: ([&pb2::Repeats]) { inner_repeats, inner_repeats2 } }
let complex_object_json = "{\"color\":\"GREEN\"," + "\"rColor\":[\"RED\",\"GREEN\",\"BLUE\"]," + "\"simple\":{\"oInt32\":-32}," + "\"rSimple\":[{\"oInt32\":-32},{\"oInt64\":\"25\"}]," + "\"repeats\":{\"rString\":[\"roses\",\"red\"]}," + "\"rRepeats\":[{\"rString\":[\"roses\",\"red\"]},{\"rString\":[\"violets\",\"blue\"]}]" + "}"
let complex_object_pretty_json = "{\n  \"color\": \"GREEN\",\n  \"rColor\": [\n    \"RED\",\n    \"GREEN\",\n    \"BLUE\"\n  ],\n  \"simple\": {\n    \"oInt32\": -32\n  },\n  \"rSimple\": [\n    {\n      \"oInt32\": -32\n    },\n    {\n      \"oInt64\": \"25\"\n    }\n  ],\n  \"repeats\": {\n    \"rString\": [\n      \"roses\",\n      \"red\"\n    ]\n  },\n  \"rRepeats\": [\n    {\n      \"rString\": [\n        \"roses\",\n        \"red\"\n      ]\n    },\n    {\n      \"rString\": [\n        \"violets\",\n        \"blue\"\n      ]\n    }\n  ]\n}"
let color_pretty_json = "{\n \"color\": 2\n}"
let color_list_pretty_json = "{\n  \"color\": 1000,\n  \"rColor\": [\n    \"RED\"\n  ]\n}"
let nummy_pretty_json = "{\n  \"nummy\": {\n    \"1\": 2,\n    \"3\": 4\n  }\n}"
let objjy_pretty_json = "{\n  \"objjy\": {\n    \"1\": {\n      \"dub\": 1\n    }\n  }\n}"
let real_number = &pb2::Real { value: proto::float64_val(3.14159265359) }
let mutable real_number_name = "Pi"
let complex_number = &pb2::Complex { imaginary: proto::float64_val(0.5772156649) }
let real_number_json = "{" + "\"value\":3.14159265359," + "\"[jsonpb_test.Complex.real_extension]\":{\"imaginary\":0.5772156649}," + "\"[jsonpb_test.name]\":\"Pi\"" + "}"
let any_simple = &pb2::KnownTypes { an: &anypb::AnyType { type_url: "something.example.com/jsonpb_test.Simple", value: ([byte]) { 1 << 3, 1 } } }
let any_simple_json = "{\"an\":{\"@type\":\"something.example.com/jsonpb_test.Simple\",\"oBool\":true}}"
let any_simple_pretty_json = "{\n  \"an\": {\n    \"@type\": \"something.example.com/jsonpb_test.Simple\",\n    \"oBool\": true\n  }\n}"
let any_well_known = &pb2::KnownTypes { an: &anypb::AnyType { type_url: "type.googleapis.com/google.protobuf.Duration", value: ([byte]) { 1 << 3, 1, 2 << 3, 0x80, 0xba, 0x8b, 0x65 } } }
let any_well_known_json = "{\"an\":{\"@type\":\"type.googleapis.com/google.protobuf.Duration\",\"value\":\"1.212s\"}}"
let any_well_known_pretty_json = "{\n  \"an\": {\n    \"@type\": \"type.googleapis.com/google.protobuf.Duration\",\n    \"value\": \"1.212s\"\n  }\n}"
let non_finites = &pb2::NonFinites { f_nan: proto::float32_val((math::nan() as float32)), f_pinf: proto::float32_val((math::inf(1) as float32)), f_ninf: proto::float32_val((math::inf(-1) as float32)), d_nan: proto::float64_val((math::nan() as float)), d_pinf: proto::float64_val((math::inf(1) as float)), d_ninf: proto::float64_val((math::inf(-1) as float)) }
let non_finites_json = "{" + "\"fNan\":\"NaN\"," + "\"fPinf\":\"Infinity\"," + "\"fNinf\":\"-Infinity\"," + "\"dNan\":\"NaN\"," + "\"dPinf\":\"Infinity\"," + "\"dNinf\":\"-Infinity\"" + "}"

function init() {
    {
        let err = proto::set_extension(real_number, pb2::e_name, &real_number_name)
        if err != nil {
            panic(err)
        }
    }
    {
        let err_1 = proto::set_extension(real_number, pb2::e_complex_real_extension, complex_number)
        if err_1 != nil {
            panic(err_1)
        }
    }
}

let marshaling_tests = ([struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string }]) { struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "simple flat object", marshaler: marshaler, pb: simple_object, json: simple_object_output_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "simple pretty object", marshaler: marshaler_all_options, pb: simple_object, json: simple_object_output_pretty_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "non-finite floats fields object", marshaler: marshaler, pb: non_finites, json: non_finites_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "repeated fields flat object", marshaler: marshaler, pb: repeats_object, json: repeats_object_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "repeated fields pretty object", marshaler: marshaler_all_options, pb: repeats_object, json: repeats_object_pretty_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "nested message/enum flat object", marshaler: marshaler, pb: complex_object, json: complex_object_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "nested message/enum pretty object", marshaler: marshaler_all_options, pb: complex_object, json: complex_object_pretty_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "enum-string flat object", marshaler: Marshaler {}, pb: &pb2::Widget { color: pb2::WIDGET_BLUE.enum() }, json: "{\"color\":\"BLUE\"}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "enum-value pretty object", marshaler: Marshaler { enums_as_ints: true, indent: " " }, pb: &pb2::Widget { color: pb2::WIDGET_BLUE.enum() }, json: color_pretty_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "unknown enum value object", marshaler: marshaler_all_options, pb: &pb2::Widget { color: (1000 as pb2::Widget_Color).enum(), r_color: ([pb2::Widget_Color]) { pb2::WIDGET_RED } }, json: color_list_pretty_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "repeated proto3 enum", marshaler: Marshaler {}, pb: &pb3::Message { r_funny: ([pb3::Message_Humour]) { pb3::MESSAGE_PUNS, pb3::MESSAGE_SLAPSTICK } }, json: "{\"rFunny\":[\"PUNS\",\"SLAPSTICK\"]}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "repeated proto3 enum as int", marshaler: Marshaler { enums_as_ints: true }, pb: &pb3::Message { r_funny: ([pb3::Message_Humour]) { pb3::MESSAGE_PUNS, pb3::MESSAGE_SLAPSTICK } }, json: "{\"rFunny\":[1,2]}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "empty value", marshaler: marshaler, pb: &pb2::Simple3 {}, json: "{}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "empty value emitted", marshaler: Marshaler { emit_defaults: true }, pb: &pb2::Simple3 {}, json: "{\"dub\":0}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "empty repeated emitted", marshaler: Marshaler { emit_defaults: true }, pb: &pb2::SimpleSlice3 {}, json: "{\"slices\":[]}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "empty map emitted", marshaler: Marshaler { emit_defaults: true }, pb: &pb2::SimpleMap3 {}, json: "{\"stringy\":{}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "nested struct null", marshaler: Marshaler { emit_defaults: true }, pb: &pb2::SimpleNull3 {}, json: "{\"simple\":null}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "map<int64, int32>", marshaler: marshaler, pb: &pb2::Mappy { nummy: ({int64: int32}) { 1: 2, 3: 4 } }, json: "{\"nummy\":{\"1\":2,\"3\":4}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "map<int64, int32>", marshaler: marshaler_all_options, pb: &pb2::Mappy { nummy: ({int64: int32}) { 1: 2, 3: 4 } }, json: nummy_pretty_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "map<string, string>", marshaler: marshaler, pb: &pb2::Mappy { strry: ({string: string}) { "\"one\"": "two", "three": "four" } }, json: "{\"strry\":{\"\\\"one\\\"\":\"two\",\"three\":\"four\"}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "map<int32, Object>", marshaler: marshaler, pb: &pb2::Mappy { objjy: ({int32: &pb2::Simple3}) { 1: &pb2::Simple3 { dub: 1 } } }, json: "{\"objjy\":{\"1\":{\"dub\":1}}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "map<int32, Object>", marshaler: marshaler_all_options, pb: &pb2::Mappy { objjy: ({int32: &pb2::Simple3}) { 1: &pb2::Simple3 { dub: 1 } } }, json: objjy_pretty_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "map<int64, string>", marshaler: marshaler, pb: &pb2::Mappy { buggy: ({int64: string}) { 1234: "yup" } }, json: "{\"buggy\":{\"1234\":\"yup\"}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "map<bool, bool>", marshaler: marshaler, pb: &pb2::Mappy { booly: ({boolean: boolean}) { false: true } }, json: "{\"booly\":{\"false\":true}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "map<string, enum>", marshaler: marshaler, pb: &pb2::Mappy { enumy: ({string: pb2::Numeral}) { "XIV": pb2::NUMERAL_ROMAN } }, json: "{\"enumy\":{\"XIV\":\"ROMAN\"}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "map<string, enum as int>", marshaler: Marshaler { enums_as_ints: true }, pb: &pb2::Mappy { enumy: ({string: pb2::Numeral}) { "XIV": pb2::NUMERAL_ROMAN } }, json: "{\"enumy\":{\"XIV\":2}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "map<int32, bool>", marshaler: marshaler, pb: &pb2::Mappy { s32_booly: ({int32: boolean}) { 1: true, 3: false, 10: true, 12: false } }, json: "{\"s32booly\":{\"1\":true,\"3\":false,\"10\":true,\"12\":false}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "map<int64, bool>", marshaler: marshaler, pb: &pb2::Mappy { s64_booly: ({int64: boolean}) { 1: true, 3: false, 10: true, 12: false } }, json: "{\"s64booly\":{\"1\":true,\"3\":false,\"10\":true,\"12\":false}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "map<uint32, bool>", marshaler: marshaler, pb: &pb2::Mappy { u32_booly: ({uint32: boolean}) { 1: true, 3: false, 10: true, 12: false } }, json: "{\"u32booly\":{\"1\":true,\"3\":false,\"10\":true,\"12\":false}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "map<uint64, bool>", marshaler: marshaler, pb: &pb2::Mappy { u64_booly: ({uint64: boolean}) { 1: true, 3: false, 10: true, 12: false } }, json: "{\"u64booly\":{\"1\":true,\"3\":false,\"10\":true,\"12\":false}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "proto2 map<int64, string>", marshaler: marshaler, pb: &pb2::Maps { m_int64_str: ({int64: string}) { 213: "cat" } }, json: "{\"mInt64Str\":{\"213\":\"cat\"}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "proto2 map<bool, Object>", marshaler: marshaler, pb: &pb2::Maps { m_bool_simple: ({boolean: &pb2::Simple}) { true: &pb2::Simple { o_int32: proto::int32_val(1) } } }, json: "{\"mBoolSimple\":{\"true\":{\"oInt32\":1}}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "oneof, not set", marshaler: marshaler, pb: &pb2::MsgWithOneof {}, json: "{}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "oneof, set", marshaler: marshaler, pb: &pb2::MsgWithOneof { union: &pb2::MsgWithOneof_Title { title: "Grand Poobah" } }, json: "{\"title\":\"Grand Poobah\"}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "oneof NullValue", marshaler: marshaler, pb: &pb2::MsgWithOneof { union: &pb2::MsgWithOneof_NullValue { null_value: stpb::NULL_VALUE_NULL_VALUE } }, json: "{\"nullValue\":null}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "force orig_name", marshaler: Marshaler { orig_name: true }, pb: &pb2::Simple { o_int32: proto::int32_val(4) }, json: "{\"o_int32\":4}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "proto2 extension", marshaler: marshaler, pb: real_number, json: real_number_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Any with message", marshaler: marshaler, pb: any_simple, json: any_simple_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Any with message and indent", marshaler: marshaler_all_options, pb: any_simple, json: any_simple_pretty_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Any with WKT", marshaler: marshaler, pb: any_well_known, json: any_well_known_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Any with WKT and indent", marshaler: marshaler_all_options, pb: any_well_known, json: any_well_known_pretty_json }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Duration empty", marshaler: marshaler, pb: &durpb::Duration {}, json: "\"0s\"" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Duration with secs", marshaler: marshaler, pb: &durpb::Duration { seconds: 3 }, json: "\"3s\"" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Duration with -secs", marshaler: marshaler, pb: &durpb::Duration { seconds: -3 }, json: "\"-3s\"" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Duration with nanos", marshaler: marshaler, pb: &durpb::Duration { nanos: 1e6 }, json: "\"0.001s\"" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Duration with -nanos", marshaler: marshaler, pb: &durpb::Duration { nanos: -1e6 }, json: "\"-0.001s\"" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Duration with large secs", marshaler: marshaler, pb: &durpb::Duration { seconds: 1e10, nanos: 1 }, json: "\"10000000000.000000001s\"" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Duration with 6-digit nanos", marshaler: marshaler, pb: &durpb::Duration { nanos: 1e4 }, json: "\"0.000010s\"" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Duration with 3-digit nanos", marshaler: marshaler, pb: &durpb::Duration { nanos: 1e6 }, json: "\"0.001s\"" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Duration with -secs -nanos", marshaler: marshaler, pb: &durpb::Duration { seconds: -123, nanos: -450 }, json: "\"-123.000000450s\"" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Duration max value", marshaler: marshaler, pb: &durpb::Duration { seconds: 315576000000, nanos: 999999999 }, json: "\"315576000000.999999999s\"" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Duration min value", marshaler: marshaler, pb: &durpb::Duration { seconds: -315576000000, nanos: -999999999 }, json: "\"-315576000000.999999999s\"" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Struct", marshaler: marshaler, pb: &pb2::KnownTypes { st: &stpb::Struct { fields: ({string: &stpb::Value}) { "one": &stpb::Value { kind: &stpb::Value_StringValue { string_value: "loneliest number" } }, "two": &stpb::Value { kind: &stpb::Value_NullValue { null_value: stpb::NULL_VALUE_NULL_VALUE } } } } }, json: "{\"st\":{\"one\":\"loneliest number\",\"two\":null}}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "empty ListValue", marshaler: marshaler, pb: &pb2::KnownTypes { lv: &stpb::ListValue {} }, json: "{\"lv\":[]}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "basic ListValue", marshaler: marshaler, pb: &pb2::KnownTypes { lv: &stpb::ListValue { values: ([&stpb::Value]) { &stpb::Value { kind: &stpb::Value_StringValue { string_value: "x" } }, &stpb::Value { kind: &stpb::Value_NullValue {} }, &stpb::Value { kind: &stpb::Value_NumberValue { number_value: 3 } }, &stpb::Value { kind: &stpb::Value_BoolValue { bool_value: true } } } } }, json: "{\"lv\":[\"x\",null,3,true]}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Timestamp", marshaler: marshaler, pb: &pb2::KnownTypes { ts: &tspb::Timestamp { seconds: 14e8, nanos: 21e6 } }, json: "{\"ts\":\"2014-05-13T16:53:20.021Z\"}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Timestamp", marshaler: marshaler, pb: &pb2::KnownTypes { ts: &tspb::Timestamp { seconds: 14e8, nanos: 0 } }, json: "{\"ts\":\"2014-05-13T16:53:20Z\"}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "number Value", marshaler: marshaler, pb: &pb2::KnownTypes { val: &stpb::Value { kind: &stpb::Value_NumberValue { number_value: 1 } } }, json: "{\"val\":1}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "null Value", marshaler: marshaler, pb: &pb2::KnownTypes { val: &stpb::Value { kind: &stpb::Value_NullValue { null_value: stpb::NULL_VALUE_NULL_VALUE } } }, json: "{\"val\":null}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "string number value", marshaler: marshaler, pb: &pb2::KnownTypes { val: &stpb::Value { kind: &stpb::Value_StringValue { string_value: "9223372036854775807" } } }, json: "{\"val\":\"9223372036854775807\"}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "list of lists Value", marshaler: marshaler, pb: &pb2::KnownTypes { val: &stpb::Value { kind: &stpb::Value_ListValue { list_value: &stpb::ListValue { values: ([&stpb::Value]) { &stpb::Value { kind: &stpb::Value_StringValue { string_value: "x" } }, &stpb::Value { kind: &stpb::Value_ListValue { list_value: &stpb::ListValue { values: ([&stpb::Value]) { &stpb::Value { kind: &stpb::Value_ListValue { list_value: &stpb::ListValue { values: ([&stpb::Value]) { &stpb::Value { kind: &stpb::Value_StringValue { string_value: "y" } } } } } }, &stpb::Value { kind: &stpb::Value_StringValue { string_value: "z" } } } } } } } } } } }, json: "{\"val\":[\"x\",[[\"y\"],\"z\"]]}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "DoubleValue", marshaler: marshaler, pb: &pb2::KnownTypes { dbl: &wpb::DoubleValue { value: 1.2 } }, json: "{\"dbl\":1.2}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "FloatValue", marshaler: marshaler, pb: &pb2::KnownTypes { flt: &wpb::FloatValue { value: 1.2 } }, json: "{\"flt\":1.2}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Int64Value", marshaler: marshaler, pb: &pb2::KnownTypes { i64: &wpb::Int64Value { value: -3 } }, json: "{\"i64\":\"-3\"}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "UInt64Value", marshaler: marshaler, pb: &pb2::KnownTypes { u64: &wpb::UInt64Value { value: 3 } }, json: "{\"u64\":\"3\"}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "Int32Value", marshaler: marshaler, pb: &pb2::KnownTypes { i32: &wpb::Int32Value { value: -4 } }, json: "{\"i32\":-4}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "UInt32Value", marshaler: marshaler, pb: &pb2::KnownTypes { u32: &wpb::UInt32Value { value: 4 } }, json: "{\"u32\":4}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "BoolValue", marshaler: marshaler, pb: &pb2::KnownTypes { bool: &wpb::BoolValue { value: true } }, json: "{\"bool\":true}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "StringValue", marshaler: marshaler, pb: &pb2::KnownTypes { str: &wpb::StringValue { value: "plush" } }, json: "{\"str\":\"plush\"}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "BytesValue", marshaler: marshaler, pb: &pb2::KnownTypes { bytes: &wpb::BytesValue { value: ("wow" as [byte]) } }, json: "{\"bytes\":\"d293\"}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "required", marshaler: marshaler, pb: &pb2::MsgWithRequired { str: proto::string_val("hello") }, json: "{\"str\":\"hello\"}" }, struct { desc: string, marshaler: Marshaler, pb: proto::Message, json: string } { desc: "required bytes", marshaler: marshaler, pb: &pb2::MsgWithRequiredBytes { byts: ([byte])::with_length(0) }, json: "{\"byts\":\"\"}" } }

export function test_marshaling(t: &testing::T) {
    for tt in marshaling_tests {
        let (json_1, err) = tt.marshaler.marshal_to_string(tt.pb)
        if err != nil {
            t.errorf("%s: marshaling error: %v", tt.desc, err)
        } else if tt.json != json_1 {
            t.errorf("%s:\ngot:  %v\nwant: %v", tt.desc, json_1, tt.json)
        }
    }
}

export function test_marshaling_nil(t: &testing::T) {
    let msg: &pb2::Simple = nil
    let m = &Marshaler {}
    {
        let (_, err) = m.marshal_to_string(msg)
        if err == nil {
            t.errorf("mashaling nil returned no error")
        }
    }
}

export function test_marshal_illegal_time(t: &testing::T) {
    let tests = ([struct { pb: proto::Message, fail: boolean }]) { struct { pb: proto::Message, fail: boolean } { pb: &durpb::Duration { seconds: 1, nanos: 0 }, fail: false }, struct { pb: proto::Message, fail: boolean } { pb: &durpb::Duration { seconds: -1, nanos: 0 }, fail: false }, struct { pb: proto::Message, fail: boolean } { pb: &durpb::Duration { seconds: 1, nanos: -1 }, fail: true }, struct { pb: proto::Message, fail: boolean } { pb: &durpb::Duration { seconds: -1, nanos: 1 }, fail: true }, struct { pb: proto::Message, fail: boolean } { pb: &durpb::Duration { seconds: 315576000001 }, fail: true }, struct { pb: proto::Message, fail: boolean } { pb: &durpb::Duration { seconds: -315576000001 }, fail: true }, struct { pb: proto::Message, fail: boolean } { pb: &durpb::Duration { seconds: 1, nanos: 1000000000 }, fail: true }, struct { pb: proto::Message, fail: boolean } { pb: &durpb::Duration { seconds: -1, nanos: -1000000000 }, fail: true }, struct { pb: proto::Message, fail: boolean } { pb: &tspb::Timestamp { seconds: 1, nanos: 1 }, fail: false }, struct { pb: proto::Message, fail: boolean } { pb: &tspb::Timestamp { seconds: 1, nanos: -1 }, fail: true }, struct { pb: proto::Message, fail: boolean } { pb: &tspb::Timestamp { seconds: 1, nanos: 1000000000 }, fail: true } }
    for tt in tests {
        let (_, err) = marshaler.marshal_to_string(tt.pb)
        if (err == nil) and tt.fail {
            t.errorf("marshaler.MarshalToString(%v) = _, <nil>; want _, <non-nil>", tt.pb)
        }
        if (err != nil) and not tt.fail {
            t.errorf("marshaler.MarshalToString(%v) = _, %v; want _, <nil>", tt.pb, err)
        }
    }
}

export function test_marshal_jsonpb_marshaler(t: &testing::T) {
    let raw_json = "{ \"foo\": \"bar\", \"baz\": [0, 1, 2, 3] }"
    let msg = DynamicMessage { raw_json: raw_json }
    let (str, err) = (&Marshaler {}).marshal_to_string(&msg)
    if err != nil {
        t.errorf("an unexpected error while marshaling JSONPBMarshaler: %v", err)
    }
    if str != raw_json {
        t.errorf("marshaling JSON produced incorrect output: got %s, wanted %s", str, raw_json)
    }
}

export function test_marshal_any_jsonpb_marshaler(t: &testing::T) {
    let msg = DynamicMessage { raw_json: "{ \"foo\": \"bar\", \"baz\": [0, 1, 2, 3] }" }
    let (a, mutable err) = ptypes::marshal_any(&msg)
    if err != nil {
        t.errorf("an unexpected error while marshaling to Any: %v", err)
    }
    let (str, _tmp) = (&Marshaler {}).marshal_to_string(a)
    err = _tmp
    if err != nil {
        t.errorf("an unexpected error while marshaling Any to JSON: %v", err)
    }
    let want = "{\"@type\":\"type.googleapis.com/" + DYNAMIC_MESSAGE_NAME + "\",\"baz\":[0,1,2,3],\"foo\":\"bar\"}"
    if str != want {
        t.errorf("marshaling JSON produced incorrect output: got %s, wanted %s", str, want)
    }
}

export function test_marshal_with_custom_validation(t: &testing::T) {
    let msg = DynamicMessage { raw_json: "{ \"foo\": \"bar\", \"baz\": [0, 1, 2, 3] }", dummy: &DynamicMessage {} }
    let (js, mutable err) = (&Marshaler {}).marshal_to_string(&msg)
    if err != nil {
        t.errorf("an unexpected error while marshaling to json: %v", err)
    }
    err = unmarshal(strings::new_reader(js), &msg)
    if err != nil {
        t.errorf("an unexpected error while unmarshaling from json: %v", err)
    }
}

// Test marshaling message containing unset required fields should produce error.
export function test_marshal_unset_required_fields(t: &testing::T) {
    let msg_ext = &pb2::Real {}
    proto::set_extension(msg_ext, pb2::e_extm, &pb2::MsgWithRequired {})
    let tests = ([struct { desc: string, marshaler: &Marshaler, pb: proto::Message }]) { struct { desc: string, marshaler: &Marshaler, pb: proto::Message } { desc: "direct required field", marshaler: &Marshaler {}, pb: &pb2::MsgWithRequired {} }, struct { desc: string, marshaler: &Marshaler, pb: proto::Message } { desc: "direct required field + emit defaults", marshaler: &Marshaler { emit_defaults: true }, pb: &pb2::MsgWithRequired {} }, struct { desc: string, marshaler: &Marshaler, pb: proto::Message } { desc: "indirect required field", marshaler: &Marshaler {}, pb: &pb2::MsgWithIndirectRequired { subm: &pb2::MsgWithRequired {} } }, struct { desc: string, marshaler: &Marshaler, pb: proto::Message } { desc: "indirect required field + emit defaults", marshaler: &Marshaler { emit_defaults: true }, pb: &pb2::MsgWithIndirectRequired { subm: &pb2::MsgWithRequired {} } }, struct { desc: string, marshaler: &Marshaler, pb: proto::Message } { desc: "direct required wkt field", marshaler: &Marshaler {}, pb: &pb2::MsgWithRequiredWKT {} }, struct { desc: string, marshaler: &Marshaler, pb: proto::Message } { desc: "direct required wkt field + emit defaults", marshaler: &Marshaler { emit_defaults: true }, pb: &pb2::MsgWithRequiredWKT {} }, struct { desc: string, marshaler: &Marshaler, pb: proto::Message } { desc: "direct required bytes field", marshaler: &Marshaler {}, pb: &pb2::MsgWithRequiredBytes {} }, struct { desc: string, marshaler: &Marshaler, pb: proto::Message } { desc: "required in map value", marshaler: &Marshaler {}, pb: &pb2::MsgWithIndirectRequired { map_field: ({string: &pb2::MsgWithRequired}) { "key": &pb2::MsgWithRequired {} } } }, struct { desc: string, marshaler: &Marshaler, pb: proto::Message } { desc: "required in repeated item", marshaler: &Marshaler {}, pb: &pb2::MsgWithIndirectRequired { slice_field: ([&pb2::MsgWithRequired]) { &pb2::MsgWithRequired { str: proto::string_val("hello") }, &pb2::MsgWithRequired {} } } }, struct { desc: string, marshaler: &Marshaler, pb: proto::Message } { desc: "required inside oneof", marshaler: &Marshaler {}, pb: &pb2::MsgWithOneof { union: &pb2::MsgWithOneof_MsgWithRequired { msg_with_required: &pb2::MsgWithRequired {} } } }, struct { desc: string, marshaler: &Marshaler, pb: proto::Message } { desc: "required inside extension", marshaler: &Marshaler {}, pb: msg_ext } }
    for tc in tests {
        {
            let (_, err) = tc.marshaler.marshal_to_string(tc.pb)
            if err == nil {
                t.errorf("%s: expected error while marshaling with unset required fields %+v", tc.desc, tc.pb)
            }
        }
    }
}

let unmarshaling_tests = ([struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message }]) { struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "simple flat object", unmarshaler: Unmarshaler {}, json: simple_object_input_json, pb: simple_object }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "simple pretty object", unmarshaler: Unmarshaler {}, json: simple_object_input_pretty_json, pb: simple_object }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "repeated fields flat object", unmarshaler: Unmarshaler {}, json: repeats_object_json, pb: repeats_object }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "repeated fields pretty object", unmarshaler: Unmarshaler {}, json: repeats_object_pretty_json, pb: repeats_object }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "nested message/enum flat object", unmarshaler: Unmarshaler {}, json: complex_object_json, pb: complex_object }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "nested message/enum pretty object", unmarshaler: Unmarshaler {}, json: complex_object_pretty_json, pb: complex_object }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "enum-string object", unmarshaler: Unmarshaler {}, json: "{\"color\":\"BLUE\"}", pb: &pb2::Widget { color: pb2::WIDGET_BLUE.enum() } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "enum-value object", unmarshaler: Unmarshaler {}, json: "{\n \"color\": 2\n}", pb: &pb2::Widget { color: pb2::WIDGET_BLUE.enum() } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "unknown field with allowed option", unmarshaler: Unmarshaler { allow_unknown_fields: true }, json: "{\"unknown\": \"foo\"}", pb: &pb2::Simple {} }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "proto3 enum string", unmarshaler: Unmarshaler {}, json: "{\"hilarity\":\"PUNS\"}", pb: &pb3::Message { hilarity: pb3::MESSAGE_PUNS } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "proto3 enum value", unmarshaler: Unmarshaler {}, json: "{\"hilarity\":1}", pb: &pb3::Message { hilarity: pb3::MESSAGE_PUNS } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "unknown enum value object", unmarshaler: Unmarshaler {}, json: "{\n  \"color\": 1000,\n  \"r_color\": [\n    \"RED\"\n  ]\n}", pb: &pb2::Widget { color: (1000 as pb2::Widget_Color).enum(), r_color: ([pb2::Widget_Color]) { pb2::WIDGET_RED } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "repeated proto3 enum", unmarshaler: Unmarshaler {}, json: "{\"rFunny\":[\"PUNS\",\"SLAPSTICK\"]}", pb: &pb3::Message { r_funny: ([pb3::Message_Humour]) { pb3::MESSAGE_PUNS, pb3::MESSAGE_SLAPSTICK } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "repeated proto3 enum as int", unmarshaler: Unmarshaler {}, json: "{\"rFunny\":[1,2]}", pb: &pb3::Message { r_funny: ([pb3::Message_Humour]) { pb3::MESSAGE_PUNS, pb3::MESSAGE_SLAPSTICK } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "repeated proto3 enum as mix of strings and ints", unmarshaler: Unmarshaler {}, json: "{\"rFunny\":[\"PUNS\",2]}", pb: &pb3::Message { r_funny: ([pb3::Message_Humour]) { pb3::MESSAGE_PUNS, pb3::MESSAGE_SLAPSTICK } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "unquoted int64 object", unmarshaler: Unmarshaler {}, json: "{\"oInt64\":-314}", pb: &pb2::Simple { o_int64: proto::int64_val(-314) } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "unquoted uint64 object", unmarshaler: Unmarshaler {}, json: "{\"oUint64\":123}", pb: &pb2::Simple { o_uint64: proto::uint64_val(123) } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "NaN", unmarshaler: Unmarshaler {}, json: "{\"oDouble\":\"NaN\"}", pb: &pb2::Simple { o_double: proto::float64_val(math::nan()) } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "Inf", unmarshaler: Unmarshaler {}, json: "{\"oFloat\":\"Infinity\"}", pb: &pb2::Simple { o_float: proto::float32_val((math::inf(1) as float32)) } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "-Inf", unmarshaler: Unmarshaler {}, json: "{\"oDouble\":\"-Infinity\"}", pb: &pb2::Simple { o_double: proto::float64_val(math::inf(-1)) } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "map<int64, int32>", unmarshaler: Unmarshaler {}, json: "{\"nummy\":{\"1\":2,\"3\":4}}", pb: &pb2::Mappy { nummy: ({int64: int32}) { 1: 2, 3: 4 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "map<string, string>", unmarshaler: Unmarshaler {}, json: "{\"strry\":{\"\\\"one\\\"\":\"two\",\"three\":\"four\"}}", pb: &pb2::Mappy { strry: ({string: string}) { "\"one\"": "two", "three": "four" } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "map<int32, Object>", unmarshaler: Unmarshaler {}, json: "{\"objjy\":{\"1\":{\"dub\":1}}}", pb: &pb2::Mappy { objjy: ({int32: &pb2::Simple3}) { 1: &pb2::Simple3 { dub: 1 } } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "proto2 extension", unmarshaler: Unmarshaler {}, json: real_number_json, pb: real_number }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "Any with message", unmarshaler: Unmarshaler {}, json: any_simple_json, pb: any_simple }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "Any with message and indent", unmarshaler: Unmarshaler {}, json: any_simple_pretty_json, pb: any_simple }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "Any with WKT", unmarshaler: Unmarshaler {}, json: any_well_known_json, pb: any_well_known }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "Any with WKT and indent", unmarshaler: Unmarshaler {}, json: any_well_known_pretty_json, pb: any_well_known }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "map<string, enum>", unmarshaler: Unmarshaler {}, json: "{\"enumy\":{\"XIV\":\"ROMAN\"}}", pb: &pb2::Mappy { enumy: ({string: pb2::Numeral}) { "XIV": pb2::NUMERAL_ROMAN } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "map<string, enum as int>", unmarshaler: Unmarshaler {}, json: "{\"enumy\":{\"XIV\":2}}", pb: &pb2::Mappy { enumy: ({string: pb2::Numeral}) { "XIV": pb2::NUMERAL_ROMAN } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "oneof", unmarshaler: Unmarshaler {}, json: "{\"salary\":31000}", pb: &pb2::MsgWithOneof { union: &pb2::MsgWithOneof_Salary { salary: 31000 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "oneof spec name", unmarshaler: Unmarshaler {}, json: "{\"Country\":\"Australia\"}", pb: &pb2::MsgWithOneof { union: &pb2::MsgWithOneof_Country { country: "Australia" } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "oneof orig_name", unmarshaler: Unmarshaler {}, json: "{\"Country\":\"Australia\"}", pb: &pb2::MsgWithOneof { union: &pb2::MsgWithOneof_Country { country: "Australia" } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "oneof spec name2", unmarshaler: Unmarshaler {}, json: "{\"homeAddress\":\"Australia\"}", pb: &pb2::MsgWithOneof { union: &pb2::MsgWithOneof_HomeAddress { home_address: "Australia" } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "oneof orig_name2", unmarshaler: Unmarshaler {}, json: "{\"home_address\":\"Australia\"}", pb: &pb2::MsgWithOneof { union: &pb2::MsgWithOneof_HomeAddress { home_address: "Australia" } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "oneof NullValue", unmarshaler: Unmarshaler {}, json: "{\"nullValue\":null}", pb: &pb2::MsgWithOneof { union: &pb2::MsgWithOneof_NullValue { null_value: stpb::NULL_VALUE_NULL_VALUE } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "orig_name input", unmarshaler: Unmarshaler {}, json: "{\"o_bool\":true}", pb: &pb2::Simple { o_bool: proto::bool_val(true) } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "camelName input", unmarshaler: Unmarshaler {}, json: "{\"oBool\":true}", pb: &pb2::Simple { o_bool: proto::bool_val(true) } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "Duration", unmarshaler: Unmarshaler {}, json: "{\"dur\":\"3.000s\"}", pb: &pb2::KnownTypes { dur: &durpb::Duration { seconds: 3 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "Duration", unmarshaler: Unmarshaler {}, json: "{\"dur\":\"4s\"}", pb: &pb2::KnownTypes { dur: &durpb::Duration { seconds: 4 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "Duration with unicode", unmarshaler: Unmarshaler {}, json: "{\"dur\": \"3\\u0073\"}", pb: &pb2::KnownTypes { dur: &durpb::Duration { seconds: 3 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null Duration", unmarshaler: Unmarshaler {}, json: "{\"dur\":null}", pb: &pb2::KnownTypes { dur: nil } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "Timestamp", unmarshaler: Unmarshaler {}, json: "{\"ts\":\"2014-05-13T16:53:20.021Z\"}", pb: &pb2::KnownTypes { ts: &tspb::Timestamp { seconds: 14e8, nanos: 21e6 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "Timestamp", unmarshaler: Unmarshaler {}, json: "{\"ts\":\"2014-05-13T16:53:20Z\"}", pb: &pb2::KnownTypes { ts: &tspb::Timestamp { seconds: 14e8, nanos: 0 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "Timestamp with unicode", unmarshaler: Unmarshaler {}, json: "{\"ts\": \"2014-05-13T16:53:20\\u005a\"}", pb: &pb2::KnownTypes { ts: &tspb::Timestamp { seconds: 14e8, nanos: 0 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "PreEpochTimestamp", unmarshaler: Unmarshaler {}, json: "{\"ts\":\"1969-12-31T23:59:58.999999995Z\"}", pb: &pb2::KnownTypes { ts: &tspb::Timestamp { seconds: -2, nanos: 999999995 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "ZeroTimeTimestamp", unmarshaler: Unmarshaler {}, json: "{\"ts\":\"0001-01-01T00:00:00Z\"}", pb: &pb2::KnownTypes { ts: &tspb::Timestamp { seconds: -62135596800, nanos: 0 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null Timestamp", unmarshaler: Unmarshaler {}, json: "{\"ts\":null}", pb: &pb2::KnownTypes { ts: nil } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null Struct", unmarshaler: Unmarshaler {}, json: "{\"st\": null}", pb: &pb2::KnownTypes { st: nil } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "empty Struct", unmarshaler: Unmarshaler {}, json: "{\"st\": {}}", pb: &pb2::KnownTypes { st: &stpb::Struct {} } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "basic Struct", unmarshaler: Unmarshaler {}, json: "{\"st\": {\"a\": \"x\", \"b\": null, \"c\": 3, \"d\": true}}", pb: &pb2::KnownTypes { st: &stpb::Struct { fields: ({string: &stpb::Value}) { "a": &stpb::Value { kind: &stpb::Value_StringValue { string_value: "x" } }, "b": &stpb::Value { kind: &stpb::Value_NullValue {} }, "c": &stpb::Value { kind: &stpb::Value_NumberValue { number_value: 3 } }, "d": &stpb::Value { kind: &stpb::Value_BoolValue { bool_value: true } } } } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "nested Struct", unmarshaler: Unmarshaler {}, json: "{\"st\": {\"a\": {\"b\": 1, \"c\": [{\"d\": true}, \"f\"]}}}", pb: &pb2::KnownTypes { st: &stpb::Struct { fields: ({string: &stpb::Value}) { "a": &stpb::Value { kind: &stpb::Value_StructValue { struct_value: &stpb::Struct { fields: ({string: &stpb::Value}) { "b": &stpb::Value { kind: &stpb::Value_NumberValue { number_value: 1 } }, "c": &stpb::Value { kind: &stpb::Value_ListValue { list_value: &stpb::ListValue { values: ([&stpb::Value]) { &stpb::Value { kind: &stpb::Value_StructValue { struct_value: &stpb::Struct { fields: ({string: &stpb::Value}) { "d": &stpb::Value { kind: &stpb::Value_BoolValue { bool_value: true } } } } } }, &stpb::Value { kind: &stpb::Value_StringValue { string_value: "f" } } } } } } } } } } } } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null ListValue", unmarshaler: Unmarshaler {}, json: "{\"lv\": null}", pb: &pb2::KnownTypes { lv: nil } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "empty ListValue", unmarshaler: Unmarshaler {}, json: "{\"lv\": []}", pb: &pb2::KnownTypes { lv: &stpb::ListValue {} } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "basic ListValue", unmarshaler: Unmarshaler {}, json: "{\"lv\": [\"x\", null, 3, true]}", pb: &pb2::KnownTypes { lv: &stpb::ListValue { values: ([&stpb::Value]) { &stpb::Value { kind: &stpb::Value_StringValue { string_value: "x" } }, &stpb::Value { kind: &stpb::Value_NullValue {} }, &stpb::Value { kind: &stpb::Value_NumberValue { number_value: 3 } }, &stpb::Value { kind: &stpb::Value_BoolValue { bool_value: true } } } } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "number Value", unmarshaler: Unmarshaler {}, json: "{\"val\":1}", pb: &pb2::KnownTypes { val: &stpb::Value { kind: &stpb::Value_NumberValue { number_value: 1 } } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null Value", unmarshaler: Unmarshaler {}, json: "{\"val\":null}", pb: &pb2::KnownTypes { val: &stpb::Value { kind: &stpb::Value_NullValue { null_value: stpb::NULL_VALUE_NULL_VALUE } } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "bool Value", unmarshaler: Unmarshaler {}, json: "{\"val\":true}", pb: &pb2::KnownTypes { val: &stpb::Value { kind: &stpb::Value_BoolValue { bool_value: true } } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "string Value", unmarshaler: Unmarshaler {}, json: "{\"val\":\"x\"}", pb: &pb2::KnownTypes { val: &stpb::Value { kind: &stpb::Value_StringValue { string_value: "x" } } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "string number value", unmarshaler: Unmarshaler {}, json: "{\"val\":\"9223372036854775807\"}", pb: &pb2::KnownTypes { val: &stpb::Value { kind: &stpb::Value_StringValue { string_value: "9223372036854775807" } } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "list of lists Value", unmarshaler: Unmarshaler {}, json: "{\"val\":[\"x\", [[\"y\"], \"z\"]]}", pb: &pb2::KnownTypes { val: &stpb::Value { kind: &stpb::Value_ListValue { list_value: &stpb::ListValue { values: ([&stpb::Value]) { &stpb::Value { kind: &stpb::Value_StringValue { string_value: "x" } }, &stpb::Value { kind: &stpb::Value_ListValue { list_value: &stpb::ListValue { values: ([&stpb::Value]) { &stpb::Value { kind: &stpb::Value_ListValue { list_value: &stpb::ListValue { values: ([&stpb::Value]) { &stpb::Value { kind: &stpb::Value_StringValue { string_value: "y" } } } } } }, &stpb::Value { kind: &stpb::Value_StringValue { string_value: "z" } } } } } } } } } } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "DoubleValue", unmarshaler: Unmarshaler {}, json: "{\"dbl\":1.2}", pb: &pb2::KnownTypes { dbl: &wpb::DoubleValue { value: 1.2 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "FloatValue", unmarshaler: Unmarshaler {}, json: "{\"flt\":1.2}", pb: &pb2::KnownTypes { flt: &wpb::FloatValue { value: 1.2 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "Int64Value", unmarshaler: Unmarshaler {}, json: "{\"i64\":\"-3\"}", pb: &pb2::KnownTypes { i64: &wpb::Int64Value { value: -3 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "UInt64Value", unmarshaler: Unmarshaler {}, json: "{\"u64\":\"3\"}", pb: &pb2::KnownTypes { u64: &wpb::UInt64Value { value: 3 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "Int32Value", unmarshaler: Unmarshaler {}, json: "{\"i32\":-4}", pb: &pb2::KnownTypes { i32: &wpb::Int32Value { value: -4 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "UInt32Value", unmarshaler: Unmarshaler {}, json: "{\"u32\":4}", pb: &pb2::KnownTypes { u32: &wpb::UInt32Value { value: 4 } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "BoolValue", unmarshaler: Unmarshaler {}, json: "{\"bool\":true}", pb: &pb2::KnownTypes { bool: &wpb::BoolValue { value: true } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "StringValue", unmarshaler: Unmarshaler {}, json: "{\"str\":\"plush\"}", pb: &pb2::KnownTypes { str: &wpb::StringValue { value: "plush" } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "StringValue containing escaped character", unmarshaler: Unmarshaler {}, json: "{\"str\":\"a\\/b\"}", pb: &pb2::KnownTypes { str: &wpb::StringValue { value: "a/b" } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "StructValue containing StringValue's", unmarshaler: Unmarshaler {}, json: "{\"escaped\": \"a\\/b\", \"unicode\": \"\\u00004E16\\u0000754C\"}", pb: &stpb::Struct { fields: ({string: &stpb::Value}) { "escaped": &stpb::Value { kind: &stpb::Value_StringValue { string_value: "a/b" } }, "unicode": &stpb::Value { kind: &stpb::Value_StringValue { string_value: "\u00004E16\u0000754C" } } } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "BytesValue", unmarshaler: Unmarshaler {}, json: "{\"bytes\":\"d293\"}", pb: &pb2::KnownTypes { bytes: &wpb::BytesValue { value: ("wow" as [byte]) } } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null DoubleValue", unmarshaler: Unmarshaler {}, json: "{\"dbl\":null}", pb: &pb2::KnownTypes { dbl: nil } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null FloatValue", unmarshaler: Unmarshaler {}, json: "{\"flt\":null}", pb: &pb2::KnownTypes { flt: nil } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null Int64Value", unmarshaler: Unmarshaler {}, json: "{\"i64\":null}", pb: &pb2::KnownTypes { i64: nil } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null UInt64Value", unmarshaler: Unmarshaler {}, json: "{\"u64\":null}", pb: &pb2::KnownTypes { u64: nil } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null Int32Value", unmarshaler: Unmarshaler {}, json: "{\"i32\":null}", pb: &pb2::KnownTypes { i32: nil } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null UInt32Value", unmarshaler: Unmarshaler {}, json: "{\"u32\":null}", pb: &pb2::KnownTypes { u32: nil } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null BoolValue", unmarshaler: Unmarshaler {}, json: "{\"bool\":null}", pb: &pb2::KnownTypes { bool: nil } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null StringValue", unmarshaler: Unmarshaler {}, json: "{\"str\":null}", pb: &pb2::KnownTypes { str: nil } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "null BytesValue", unmarshaler: Unmarshaler {}, json: "{\"bytes\":null}", pb: &pb2::KnownTypes { bytes: nil } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "required", unmarshaler: Unmarshaler {}, json: "{\"str\":\"hello\"}", pb: &pb2::MsgWithRequired { str: proto::string_val("hello") } }, struct { desc: string, unmarshaler: Unmarshaler, json: string, pb: proto::Message } { desc: "required bytes", unmarshaler: Unmarshaler {}, json: "{\"byts\": []}", pb: &pb2::MsgWithRequiredBytes { byts: ([byte])::with_length(0) } } }

export function test_unmarshaling(t: &testing::T) {
    for tt in unmarshaling_tests {
        let p = assert_as<proto::Message>(reflect::new(reflect::type_of(tt.pb).elem()).interface())
        let err = tt.unmarshaler.unmarshal(strings::new_reader(tt.json), p)
        if err != nil {
            t.errorf("unmarshaling %s: %v", tt.desc, err)
            continue
        }
        let exp = proto::marshal_text_string(tt.pb)
        let act = proto::marshal_text_string(p)
        if (exp as string) != (act as string) {
            t.errorf("%s: got [%s] want [%s]", tt.desc, act, exp)
        }
    }
}

export function test_unmarshal_null_array(t: &testing::T) {
    let repeats: pb2::Repeats = pb2::Repeats {}
    {
        let err = unmarshal_string("{\"rBool\":null}", &repeats)
        if err != nil {
            t.fatal(err)
        }
    }
    if not proto::equal(&repeats, &pb2::Repeats {}) {
        t.errorf("got non-nil fields in [%#v]", repeats)
    }
}

export function test_unmarshal_null_object(t: &testing::T) {
    let maps: pb2::Maps = pb2::Maps {}
    {
        let err = unmarshal_string("{\"mInt64Str\":null}", &maps)
        if err != nil {
            t.fatal(err)
        }
    }
    if not proto::equal(&maps, &pb2::Maps {}) {
        t.errorf("got non-nil fields in [%#v]", maps)
    }
}

export function test_unmarshal_next(t: &testing::T) {
    let tests = unmarshaling_tests[..<5]
    let b: bytes::Buffer = bytes::Buffer {}
    for tt in tests {
        b.write_string(tt.json)
    }
    let dec = json::new_decoder(&b)
    for tt_1 in tests {
        let p = assert_as<proto::Message>(reflect::new(reflect::type_of(tt_1.pb).elem()).interface())
        let err = tt_1.unmarshaler.unmarshal_next(dec, p)
        if err != nil {
            t.errorf("%s: %v", tt_1.desc, err)
            continue
        }
        let exp = proto::marshal_text_string(tt_1.pb)
        let act = proto::marshal_text_string(p)
        if (exp as string) != (act as string) {
            t.errorf("%s: got [%s] want [%s]", tt_1.desc, act, exp)
        }
    }
    let p_1 = &pb2::Simple {}
    let err_1 = (&Unmarshaler {}).unmarshal_next(dec, p_1)
    if err_1 != io::eof {
        t.errorf("eof: got %v, want io.EOF", err_1)
    }
}

let unmarshaling_should_error = ([struct { desc: string, in: string, pb: proto::Message }]) { struct { desc: string, in: string, pb: proto::Message } { desc: "a value", in: "666", pb: &pb2::Simple {} }, struct { desc: string, in: string, pb: proto::Message } { desc: "gibberish", in: "{adskja123;l23=-=", pb: &pb2::Simple {} }, struct { desc: string, in: string, pb: proto::Message } { desc: "unknown field", in: "{\"unknown\": \"foo\"}", pb: &pb2::Simple {} }, struct { desc: string, in: string, pb: proto::Message } { desc: "unknown enum name", in: "{\"hilarity\":\"DAVE\"}", pb: &pb3::Message {} }, struct { desc: string, in: string, pb: proto::Message } { desc: "Duration containing invalid character", in: "{\"dur\": \"3\\U0073\"}", pb: &pb2::KnownTypes {} }, struct { desc: string, in: string, pb: proto::Message } { desc: "Timestamp containing invalid character", in: "{\"ts\": \"2014-05-13T16:53:20\\U005a\"}", pb: &pb2::KnownTypes {} }, struct { desc: string, in: string, pb: proto::Message } { desc: "StringValue containing invalid character", in: "{\"str\": \"\\U00004E16\\U0000754C\"}", pb: &pb2::KnownTypes {} }, struct { desc: string, in: string, pb: proto::Message } { desc: "StructValue containing invalid character", in: "{\"str\": \"\\U00004E16\\U0000754C\"}", pb: &stpb::Struct {} }, struct { desc: string, in: string, pb: proto::Message } { desc: "repeated proto3 enum with non array input", in: "{\"rFunny\":\"PUNS\"}", pb: &pb3::Message { r_funny: ([pb3::Message_Humour])::with_length(0) } }, struct { desc: string, in: string, pb: proto::Message } { desc: "unknown extension field", in: "{\"[ext_unknown]\": \"value\"}", pb: &pb2::Real {} }, struct { desc: string, in: string, pb: proto::Message } { desc: "extension field for wrong message", in: "{\"[jsonpb_test.name]\": \"value\"}", pb: &pb2::Complex {} } }

export function test_unmarshaling_bad_input(t: &testing::T) {
    for tt in unmarshaling_should_error {
        let err = unmarshal_string(tt.in, tt.pb)
        if err == nil {
            t.errorf("expected error while parsing %q", tt.desc)
        }
    }
}

type FuncResolver = (turl: string) -> (proto::Message, Error)

export function (fn: FuncResolver).resolve(turl: string) -> (proto::Message, Error) {
    return fn(turl)
}

export function test_any_with_custom_resolver(t: &testing::T) {
    let mutable resolved_type_urls: [string] = nil
    let resolver = (function(turl: string) -> (proto::Message, Error) {
        resolved_type_urls = resolved_type_urls.appending(turl)
        return (&pb2::Simple {}, nil)
    } as FuncResolver)
    let msg = &pb2::Simple { o_bytes: ([byte]) { 1, 2, 3, 4 }, o_bool: proto::bool_val(true), o_string: proto::string_val("foobar"), o_int64: proto::int64_val(1020304) }
    let (msg_bytes, mutable err) = proto::marshal(msg)
    if err != nil {
        t.errorf("an unexpected error while marshaling message: %v", err)
    }
    let any_1 = &anypb::AnyType { type_url: "https://foobar.com/some.random.MessageKind", value: msg_bytes }
    let m = Marshaler { any_resolver: resolver }
    let (js, _tmp) = m.marshal_to_string(any_1)
    err = _tmp
    if err != nil {
        t.errorf("an unexpected error while marshaling any to JSON: %v", err)
    }
    if resolved_type_urls.length() != 1 {
        t.errorf("custom resolver was not invoked during marshaling")
    } else if resolved_type_urls[0] != "https://foobar.com/some.random.MessageKind" {
        t.errorf("custom resolver was invoked with wrong URL: got %q, wanted %q", resolved_type_urls[0], "https://foobar.com/some.random.MessageKind")
    }
    let wanted = "{\"@type\":\"https://foobar.com/some.random.MessageKind\",\"oBool\":true,\"oInt64\":\"1020304\",\"oString\":\"foobar\",\"oBytes\":\"AQIDBA==\"}"
    if js != wanted {
        t.errorf("marshaling JSON produced incorrect output: got %s, wanted %s", js, wanted)
    }
    let u = Unmarshaler { any_resolver: resolver }
    let round_trip = &anypb::AnyType {}
    err = u.unmarshal(bytes::new_reader((js as [byte])), round_trip)
    if err != nil {
        t.errorf("an unexpected error while unmarshaling any from JSON: %v", err)
    }
    if resolved_type_urls.length() != 2 {
        t.errorf("custom resolver was not invoked during marshaling")
    } else if resolved_type_urls[1] != "https://foobar.com/some.random.MessageKind" {
        t.errorf("custom resolver was invoked with wrong URL: got %q, wanted %q", resolved_type_urls[1], "https://foobar.com/some.random.MessageKind")
    }
    if not proto::equal(any_1, round_trip) {
        t.errorf("message contents not set correctly after unmarshaling JSON: got %s, wanted %s", round_trip, any_1)
    }
}

export function test_unmarshal_jsonpb_unmarshaler(t: &testing::T) {
    let raw_json = "{ \"foo\": \"bar\", \"baz\": [0, 1, 2, 3] }"
    let msg: DynamicMessage = DynamicMessage {}
    {
        let err = unmarshal(strings::new_reader(raw_json), &msg)
        if err != nil {
            t.errorf("an unexpected error while parsing into JSONPBUnmarshaler: %v", err)
        }
    }
    if msg.raw_json != raw_json {
        t.errorf("message contents not set correctly after unmarshaling JSON: got %s, wanted %s", msg.raw_json, raw_json)
    }
}

export function test_unmarshal_null_with_jsonpb_unmarshaler(t: &testing::T) {
    let raw_json = "{\"stringField\":null}"
    let ptr_field_msg: PtrFieldMessage = PtrFieldMessage {}
    {
        let err = unmarshal(strings::new_reader(raw_json), &ptr_field_msg)
        if err != nil {
            t.errorf("unmarshal error: %v", err)
        }
    }
    let want = PtrFieldMessage { string_field: &StringField { is_set: true, string_value: "null" } }
    if not proto::equal(&ptr_field_msg, &want) {
        t.errorf("unmarshal result StringField: got %v, want %v", ptr_field_msg, want)
    }
}

export function test_unmarshal_any_jsonpb_unmarshaler(t: &testing::T) {
    let raw_json = "{ \"@type\": \"blah.com/" + DYNAMIC_MESSAGE_NAME + "\", \"foo\": \"bar\", \"baz\": [0, 1, 2, 3] }"
    let got: anypb::AnyType = anypb::AnyType {}
    {
        let err = unmarshal(strings::new_reader(raw_json), &got)
        if err != nil {
            t.errorf("an unexpected error while parsing into JSONPBUnmarshaler: %v", err)
        }
    }
    let dm = &DynamicMessage { raw_json: "{\"baz\":[0,1,2,3],\"foo\":\"bar\"}" }
    let mutable want: anypb::AnyType = anypb::AnyType {}
    {
        let (b, err_1) = proto::marshal(dm)
        if err_1 != nil {
            t.errorf("an unexpected error while marshaling message: %v", err_1)
        } else {
            want.type_url = "blah.com/" + DYNAMIC_MESSAGE_NAME
            want.value = b
        }
    }
    if not proto::equal(&got, &want) {
        t.errorf("message contents not set correctly after unmarshaling JSON: got %v, wanted %v", &got, &want)
    }
}

const DYNAMIC_MESSAGE_NAME = "github_com.golang.protobuf.jsonpb.dynamicMessage"

function init() {
    proto::register_type((nil as (&DynamicMessage)), DYNAMIC_MESSAGE_NAME)
}

struct PtrFieldMessage {
    export string_field: &StringField `protobuf:"bytes,1,opt,name=stringField" json:"StringField"`,
}

export function (m: &PtrFieldMessage).reset() {
}

export function (m: &PtrFieldMessage).string() -> string {
    return m.string_field.string_value
}

export function (m: &PtrFieldMessage).proto_message() {
}

export function (m: &PtrFieldMessage).descriptor() -> ([byte], [integer]) {
    return (test_message_fd, ([integer]) { 0 })
}

struct StringField {
    export is_set: boolean `protobuf:"varint,1,opt,name=isSet" json:"IsSet"`,
    export string_value: string `protobuf:"bytes,2,opt,name=stringValue" json:"StringValue"`,
}

export function (s: &StringField).reset() {
}

export function (s: &StringField).string() -> string {
    return s.string_value
}

export function (s: &StringField).proto_message() {
}

export function (s: &StringField).descriptor() -> ([byte], [integer]) {
    return (test_message_fd, ([integer]) { 1 })
}

export function (mutable s: &StringField).unmarshal_jsonpb(jum: &Unmarshaler, js: [byte]) -> Error {
    s.is_set = true
    s.string_value = (js as string)
    return nil
}

// dynamicMessage implements protobuf.Message but is not a normal generated message type.
// It provides implementations of JSONPBMarshaler and JSONPBUnmarshaler for JSON support.
struct DynamicMessage {
    export raw_json: string `protobuf:"bytes,1,opt,name=rawJson" json:"RawJson"`,
    export dummy: &DynamicMessage `protobuf:"bytes,2,opt,name=dummy" json:"Dummy"`,
}

export function (mutable m: &DynamicMessage).reset() {
    m.raw_json = "{}"
}

export function (m: &DynamicMessage).string() -> string {
    return m.raw_json
}

export function (m: &DynamicMessage).proto_message() {
}

export function (m: &DynamicMessage).descriptor() -> ([byte], [integer]) {
    return (test_message_fd, ([integer]) { 2 })
}

export function (m: &DynamicMessage).marshal_jsonpb(jm: &Marshaler) -> ([byte], Error) {
    return ((m.raw_json as [byte]), nil)
}

export function (mutable m: &DynamicMessage).unmarshal_jsonpb(jum: &Unmarshaler, js: [byte]) -> Error {
    m.raw_json = (js as string)
    return nil
}

let test_message_fd = function() -> [byte] {
    let fd = &descpb::FileDescriptorProto {}
    proto::unmarshal_text("\n\t\tname:    \"jsonpb.proto\"\n\t\tpackage: \"github_com.golang.protobuf.jsonpb\"\n\t\tsyntax:  \"proto3\"\n\t\tmessage_type: [{\n\t\t\tname: \"ptrFieldMessage\"\n\t\t\tfield: [\n\t\t\t\t{name:\"stringField\" number:1 label:LABEL_OPTIONAL type:TYPE_MESSAGE type_name:\".github_com.golang.protobuf.jsonpb.stringField\"}\n\t\t\t]\n\t\t}, {\n\t\t\tname: \"stringField\"\n\t\t\tfield: [\n\t\t\t\t{name:\"isSet\"       number:1 label:LABEL_OPTIONAL type:TYPE_BOOL},\n\t\t\t\t{name:\"stringValue\" number:2 label:LABEL_OPTIONAL type:TYPE_STRING}\n\t\t\t]\n\t\t}, {\n\t\t\tname: \"dynamicMessage\"\n\t\t\tfield: [\n\t\t\t\t{name:\"rawJson\" number:1 label:LABEL_OPTIONAL type:TYPE_BYTES},\n\t\t\t\t{name:\"dummy\"   number:2 label:LABEL_OPTIONAL type:TYPE_MESSAGE type_name:\".github_com.golang.protobuf.jsonpb.dynamicMessage\"}\n\t\t\t]\n\t\t}]\n\t", fd)
    let (b, _) = proto::marshal(fd)
    let buf: bytes::Buffer = bytes::Buffer {}
    let zw = gzip::new_writer(&buf)
    zw.write(b)
    zw.close()
    return buf.bytes()
}()

// Test unmarshaling message containing unset required fields should produce error.
export function test_unmarshal_unset_required_fields(t: &testing::T) {
    let tests = ([struct { desc: string, pb: proto::Message, json: string }]) { struct { desc: string, pb: proto::Message, json: string } { desc: "direct required field missing", pb: &pb2::MsgWithRequired {}, json: "{}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "direct required field set to null", pb: &pb2::MsgWithRequired {}, json: "{\"str\": null}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "indirect required field missing", pb: &pb2::MsgWithIndirectRequired {}, json: "{\"subm\": {}}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "indirect required field set to null", pb: &pb2::MsgWithIndirectRequired {}, json: "{\"subm\": {\"str\": null}}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "direct required bytes field missing", pb: &pb2::MsgWithRequiredBytes {}, json: "{}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "direct required bytes field set to null", pb: &pb2::MsgWithRequiredBytes {}, json: "{\"byts\": null}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "direct required wkt field missing", pb: &pb2::MsgWithRequiredWKT {}, json: "{}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "direct required wkt field set to null", pb: &pb2::MsgWithRequiredWKT {}, json: "{\"str\": null}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "any containing message with required field set to null", pb: &pb2::KnownTypes {}, json: "{\"an\": {\"@type\": \"example.com/jsonpb.MsgWithRequired\", \"str\": null}}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "any containing message with missing required field", pb: &pb2::KnownTypes {}, json: "{\"an\": {\"@type\": \"example.com/jsonpb.MsgWithRequired\"}}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "missing required in map value", pb: &pb2::MsgWithIndirectRequired {}, json: "{\"map_field\": {\"a\": {}, \"b\": {\"str\": \"hi\"}}}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "required in map value set to null", pb: &pb2::MsgWithIndirectRequired {}, json: "{\"map_field\": {\"a\": {\"str\": \"hello\"}, \"b\": {\"str\": null}}}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "missing required in slice item", pb: &pb2::MsgWithIndirectRequired {}, json: "{\"slice_field\": [{}, {\"str\": \"hi\"}]}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "required in slice item set to null", pb: &pb2::MsgWithIndirectRequired {}, json: "{\"slice_field\": [{\"str\": \"hello\"}, {\"str\": null}]}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "required inside oneof missing", pb: &pb2::MsgWithOneof {}, json: "{\"msgWithRequired\": {}}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "required inside oneof set to null", pb: &pb2::MsgWithOneof {}, json: "{\"msgWithRequired\": {\"str\": null}}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "required field in extension missing", pb: &pb2::Real {}, json: "{\"[jsonpb.extm]\":{}}" }, struct { desc: string, pb: proto::Message, json: string } { desc: "required field in extension set to null", pb: &pb2::Real {}, json: "{\"[jsonpb.extm]\":{\"str\": null}}" } }
    for tc in tests {
        {
            let err = unmarshal_string(tc.json, tc.pb)
            if err == nil {
                t.errorf("%s: expected error while unmarshaling with unset required fields %s", tc.desc, tc.json)
            }
        }
    }
}
