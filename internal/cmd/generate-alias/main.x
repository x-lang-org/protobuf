// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:generate go run . -execute

module main

import flag
import fmt
import io.ioutil
import os
import os.exec
import path
import path.filepath
import strings
import "github.com/golang/protobuf/proto"
import "google.golang.org/protobuf/cmd/protoc-gen-go/internal_gengo" as gengo
import "google.golang.org/protobuf/compiler/protogen"
import "google.golang.org/protobuf/reflect/protodesc"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/types/descriptorpb"
import "google.golang.org/protobuf/types/known/anypb"
import "google.golang.org/protobuf/types/known/durationpb"
import "google.golang.org/protobuf/types/known/emptypb"
import "google.golang.org/protobuf/types/known/structpb"
import "google.golang.org/protobuf/types/known/timestamppb"
import "google.golang.org/protobuf/types/known/wrapperspb"
import "google.golang.org/protobuf/types/pluginpb"

function main() {
    let run = flag::bool_val("execute", false, "Write generated files to destination.")
    flag::parse()
    let files = ([struct { old_go_pkg: string, new_go_pkg: string, pb_desc: protoreflect::FileDescriptor }]) { struct { old_go_pkg: string, new_go_pkg: string, pb_desc: protoreflect::FileDescriptor } { old_go_pkg: "github.com/golang/protobuf/protoc-gen-go/descriptor;descriptor", new_go_pkg: "google.golang.org/protobuf/types/descriptorpb", pb_desc: descriptorpb::file_google_protobuf_descriptor_proto }, struct { old_go_pkg: string, new_go_pkg: string, pb_desc: protoreflect::FileDescriptor } { old_go_pkg: "github.com/golang/protobuf/protoc-gen-go/plugin;plugin_go", new_go_pkg: "google.golang.org/protobuf/types/pluginpb", pb_desc: pluginpb::file_google_protobuf_compiler_plugin_proto }, struct { old_go_pkg: string, new_go_pkg: string, pb_desc: protoreflect::FileDescriptor } { old_go_pkg: "github.com/golang/protobuf/ptypes/any;any", new_go_pkg: "google.golang.org/protobuf/types/known/anypb", pb_desc: anypb::file_google_protobuf_any_proto }, struct { old_go_pkg: string, new_go_pkg: string, pb_desc: protoreflect::FileDescriptor } { old_go_pkg: "github.com/golang/protobuf/ptypes/duration;duration", new_go_pkg: "google.golang.org/protobuf/types/known/durationpb", pb_desc: durationpb::file_google_protobuf_duration_proto }, struct { old_go_pkg: string, new_go_pkg: string, pb_desc: protoreflect::FileDescriptor } { old_go_pkg: "github.com/golang/protobuf/ptypes/timestamp;timestamp", new_go_pkg: "google.golang.org/protobuf/types/known/timestamppb", pb_desc: timestamppb::file_google_protobuf_timestamp_proto }, struct { old_go_pkg: string, new_go_pkg: string, pb_desc: protoreflect::FileDescriptor } { old_go_pkg: "github.com/golang/protobuf/ptypes/wrappers;wrappers", new_go_pkg: "google.golang.org/protobuf/types/known/wrapperspb", pb_desc: wrapperspb::file_google_protobuf_wrappers_proto }, struct { old_go_pkg: string, new_go_pkg: string, pb_desc: protoreflect::FileDescriptor } { old_go_pkg: "github.com/golang/protobuf/ptypes/struct;structpb", new_go_pkg: "google.golang.org/protobuf/types/known/structpb", pb_desc: structpb::file_google_protobuf_struct_proto }, struct { old_go_pkg: string, new_go_pkg: string, pb_desc: protoreflect::FileDescriptor } { old_go_pkg: "github.com/golang/protobuf/ptypes/empty;empty", new_go_pkg: "google.golang.org/protobuf/types/known/emptypb", pb_desc: emptypb::file_google_protobuf_empty_proto } }
    let mutable req: pluginpb::CodeGeneratorRequest = pluginpb::CodeGeneratorRequest {}
    let mutable flags: [string] = nil
    for file in files {
        let pkg_path = file.old_go_pkg[..<strings::index_byte(file.old_go_pkg, ';')]
        let fd = &descriptorpb::FileDescriptorProto { name: proto::string_val(pkg_path + "/" + path::base(pkg_path) + ".proto"), syntax: proto::string_val(file.pb_desc.syntax().string()), dependency: ([string]) { file.pb_desc.path() }, public_dependency: ([int32]) { 0 }, options: &descriptorpb::FileOptions { go_package: proto::string_val(file.old_go_pkg) } }
        req.proto_file = req.proto_file.appending_all([protodesc::to_file_descriptor_proto(file.pb_desc), fd])
        req.file_to_generate = req.file_to_generate.appending(fd.get_name())
        flags = flags.appending("M" + file.pb_desc.path() + "=" + file.new_go_pkg)
    }
    req.parameter = proto::string_val(strings::join(flags, ","))
    let (gen, err) = protogen::Options {}.new(&req)
    check(err)
    for file_1 in gen.files {
        if file_1.generate {
            gengo::generate_version_markers = false
            gengo::generate_file(gen, file_1)
        }
    }
    let resp = gen.response()
    if resp.error != nil {
        panic("gengo error: " + resp.get_error())
    }
    for file_2 in resp.file {
        let (rel_path, err_1) = filepath::rel(filepath::from_slash("github.com/golang/protobuf"), file_2.get_name())
        check(err_1)
        check(ioutil::write_file(rel_path + ".bak", (file_2.get_content() as [byte]), 0664))
        if *run {
            fmt::println("#", rel_path)
            check(os::rename(rel_path + ".bak", rel_path))
        } else {
            let mutable cmd = exec::command("diff", rel_path, rel_path + ".bak", "-N", "-u")
            cmd.stdout = os::stdout
            cmd.run()
            os::remove(rel_path + ".bak")
        }
    }
}

function check(err: Error) {
    if err != nil {
        panic(err)
    }
}
