// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// protoc-gen-go is a plugin for the Google protocol buffer compiler to generate
// Go code. Install it by building this program and making it accessible within
// your PATH with the name:
//
//	protoc-gen-go
//
// The 'go' suffix becomes part of the argument for the protocol compiler,
// such that it can be invoked as:
//
//	protoc --go_out=paths=source_relative:. path/to/file.proto
//
// This generates Go bindings for the protocol buffer defined by file.proto.
// With that input, the output will be written to:
//
//	path/to/file.pb.go
//
// See the README and documentation for protocol buffers to learn more:
//
//	https://developers.google.com/protocol-buffers/

module main

import flag
import fmt
import strings
import "github.com/golang/protobuf/internal/gengogrpc"
import "google.golang.org/protobuf/cmd/protoc-gen-go/internal_gengo" as gengo
import "google.golang.org/protobuf/compiler/protogen"

function main() {
    let flags: flag::FlagSet = flag::FlagSet {}
    let plugins = flags.string("plugins", "", "list of plugins to enable (supported values: grpc)")
    let import_prefix = flags.string("import_prefix", "", "prefix to prepend to import paths")
    let import_rewrite_func = function(import_path: protogen::GoImportPath) -> protogen::GoImportPath {
        when import_path is {
            "context" | "fmt" | "math" => {
                return import_path
            }
        }
        if *import_prefix != "" {
            return ((*import_prefix) as protogen::GoImportPath) + import_path
        }
        return import_path
    }
    protogen::Options { param_func: flags.set, import_rewrite_func: import_rewrite_func }.run(function(mutable gen: &protogen::Plugin) -> Error {
        let mutable grpc = false
        for plugin in strings::split(*plugins, ",") {
            when plugin is {
                "grpc" => {
                    grpc = true
                }
                "" => {
                }
                _ => {
                    return fmt::errorf("protoc-gen-go: unknown plugin %q", plugin)
                }
            }
        }
        for f in gen.files {
            if not f.generate {
                continue
            }
            let g = gengo::generate_file(gen, f)
            if grpc {
                gengogrpc::generate_file_content(gen, f, g)
            }
        }
        gen.supported_features = gengo::supported_features
        return nil
    })
}
