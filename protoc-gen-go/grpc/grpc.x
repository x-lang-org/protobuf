// Copyright 2015 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package grpc is deprecated.
//
// This package is excluded from the Go protocol buffer compatibility guarantee
// and may be deleted at some point in the future.
//
// Deprecated: Do not use.

module grpc

import fmt
import strconv
import strings
import "github.com/golang/protobuf/protoc-gen-go/descriptor" as pb
import "github.com/golang/protobuf/protoc-gen-go/generator"

// generatedCodeVersion indicates a version of the generated code.
// It is incremented whenever an incompatibility between the generated code and
// the grpc package is introduced; the generated code references
// a constant, grpc.SupportPackageIsVersionN (where N is generatedCodeVersion).
const GENERATED_CODE_VERSION = 6

// Paths for packages used by code generated in this file,
// relative to the import_prefix of the generator.Generator.
const CONTEXT_PKG_PATH = "context"
const GRPC_PKG_PATH = "google.golang.org/grpc"
const CODE_PKG_PATH = "google.golang.org/grpc/codes"
const STATUS_PKG_PATH = "google.golang.org/grpc/status"

function init() {
    generator::register_plugin(&Grpc {})
}

// grpc is an implementation of the Go protocol buffer compiler's
// plugin architecture.  It generates bindings for gRPC support.
struct Grpc {
    gen: &generator::Generator,
}

// Name returns the name of this plugin, "grpc".
export function (g: &Grpc).name() -> string {
    return "grpc"
}

// The names for packages imported in the generated code.
// They may vary from the final path component of the import path
// if the name is used by other packages.
let mutable context_pkg: string
let mutable grpc_pkg: string

// Init initializes the plugin.
export function (mutable g: &Grpc).init(gen: &generator::Generator) {
    g.gen = gen
}

// Given a type name defined in a .proto, return its object.
// Also record that we're using it, to guarantee the associated import.
function (g: &Grpc).object_named(name: string) -> generator::Object {
    g.gen.record_type_use(name)
    return g.gen.object_named(name)
}

// Given a type name defined in a .proto, return its name as we will print it.
function (g: &Grpc).type_name(str: string) -> string {
    return g.gen.type_name(g.object_named(str))
}

// P forwards to g.gen.P.
export function (g: &Grpc).p(args: [any]...) {
    g.gen.p(args...)
}

// Generate generates code for the services in the given file.
export function (g: &Grpc).generate(file: &generator::FileDescriptor) {
    if file.FileDescriptorProto.service.length() == 0 {
        return
    }
    context_pkg = (g.gen.add_import(CONTEXT_PKG_PATH) as string)
    grpc_pkg = (g.gen.add_import(GRPC_PKG_PATH) as string)
    g.p("// Reference imports to suppress errors if they are not otherwise used.")
    g.p("var _ ", context_pkg, ".Context")
    g.p("var _ ", grpc_pkg, ".ClientConnInterface")
    g.p()
    g.p("// This is a compile-time assertion to ensure that this generated file")
    g.p("// is compatible with the grpc package it is being compiled against.")
    g.p("const _ = ", grpc_pkg, ".SupportPackageIsVersion", GENERATED_CODE_VERSION)
    g.p()
    for (i, service) in file.FileDescriptorProto.service {
        g.generate_service(file, service, i)
    }
}

// GenerateImports generates the import declaration for this file.
export function (g: &Grpc).generate_imports(file: &generator::FileDescriptor) {
}

// reservedClientName records whether a client name is reserved on the client side.
let reserved_client_name = ({string: boolean})::new()

function unexport(s: string) -> string {
    return strings::to_lower(s[..<1]) + s[1..]
}

// deprecationComment is the standard comment added to deprecated
// messages, fields, enums, and enum values.
let deprecation_comment = "// Deprecated: Do not use."

// generateService generates all the code for the named service.
function (g: &Grpc).generate_service(file: &generator::FileDescriptor, service: &pb::ServiceDescriptorProto, index: integer) {
    let path = fmt::sprintf("6,%d", index)
    let orig_serv_name = service.get_name()
    let mutable full_serv_name = orig_serv_name
    {
        let pkg = file.get_package()
        if pkg != "" {
            full_serv_name = pkg + "." + full_serv_name
        }
    }
    let serv_name = generator::camel_case(orig_serv_name)
    let deprecated = service.get_options().get_deprecated()
    g.p()
    g.p(fmt::sprintf("// %sClient is the client API for %s service.\n//\n// For semantics around ctx use and closing/ending streaming RPCs, please refer to https://godoc.org/google.golang.org/grpc#ClientConn.NewStream.", serv_name, serv_name))
    if deprecated {
        g.p("//")
        g.p(deprecation_comment)
    }
    g.p("type ", serv_name, "Client interface {")
    for (i, method) in service.method {
        g.gen.print_comments(fmt::sprintf("%s,2,%d", path, i))
        if method.get_options().get_deprecated() {
            g.p("//")
            g.p(deprecation_comment)
        }
        g.p(g.generate_client_signature(serv_name, method))
    }
    g.p("}")
    g.p()
    g.p("type ", unexport(serv_name), "Client struct {")
    g.p("cc ", grpc_pkg, ".ClientConnInterface")
    g.p("}")
    g.p()
    if deprecated {
        g.p(deprecation_comment)
    }
    g.p("func New", serv_name, "Client (cc ", grpc_pkg, ".ClientConnInterface) ", serv_name, "Client {")
    g.p("return &", unexport(serv_name), "Client{cc}")
    g.p("}")
    g.p()
    let mutable method_index: integer = 0
    let mutable stream_index: integer = 0
    let service_desc_var = "_" + serv_name + "_serviceDesc"
    for method_1 in service.method {
        let mutable desc_expr: string = ""
        if not method_1.get_server_streaming() and not method_1.get_client_streaming() {
            desc_expr = fmt::sprintf("&%s.Methods[%d]", service_desc_var, method_index)
            method_index += 1
        } else {
            desc_expr = fmt::sprintf("&%s.Streams[%d]", service_desc_var, stream_index)
            stream_index += 1
        }
        g.generate_client_method(serv_name, full_serv_name, service_desc_var, method_1, desc_expr)
    }
    let server_type = serv_name + "Server"
    g.p("// ", server_type, " is the server API for ", serv_name, " service.")
    if deprecated {
        g.p("//")
        g.p(deprecation_comment)
    }
    g.p("type ", server_type, " interface {")
    for (i_1, method_2) in service.method {
        g.gen.print_comments(fmt::sprintf("%s,2,%d", path, i_1))
        if method_2.get_options().get_deprecated() {
            g.p("//")
            g.p(deprecation_comment)
        }
        g.p(g.generate_server_signature(serv_name, method_2))
    }
    g.p("}")
    g.p()
    if deprecated {
        g.p(deprecation_comment)
    }
    g.generate_unimplemented_server(serv_name, service)
    if deprecated {
        g.p(deprecation_comment)
    }
    g.p("func Register", serv_name, "Server(s *", grpc_pkg, ".Server, srv ", server_type, ") {")
    g.p("s.RegisterService(&", service_desc_var, ", srv)")
    g.p("}")
    g.p()
    let mutable handler_names: [string] = nil
    for method_3 in service.method {
        let hname = g.generate_server_method(serv_name, full_serv_name, method_3)
        handler_names = handler_names.appending(hname)
    }
    g.p("var ", service_desc_var, " = ", grpc_pkg, ".ServiceDesc {")
    g.p("ServiceName: ", strconv::quote(full_serv_name), ",")
    g.p("HandlerType: (*", server_type, ")(nil),")
    g.p("Methods: []", grpc_pkg, ".MethodDesc{")
    for (i_2, method_4) in service.method {
        if method_4.get_server_streaming() or method_4.get_client_streaming() {
            continue
        }
        g.p("{")
        g.p("MethodName: ", strconv::quote(method_4.get_name()), ",")
        g.p("Handler: ", handler_names[i_2], ",")
        g.p("},")
    }
    g.p("},")
    g.p("Streams: []", grpc_pkg, ".StreamDesc{")
    for (i_3, method_5) in service.method {
        if not method_5.get_server_streaming() and not method_5.get_client_streaming() {
            continue
        }
        g.p("{")
        g.p("StreamName: ", strconv::quote(method_5.get_name()), ",")
        g.p("Handler: ", handler_names[i_3], ",")
        if method_5.get_server_streaming() {
            g.p("ServerStreams: true,")
        }
        if method_5.get_client_streaming() {
            g.p("ClientStreams: true,")
        }
        g.p("},")
    }
    g.p("},")
    g.p("Metadata: \"", file.get_name(), "\",")
    g.p("}")
    g.p()
}

// generateUnimplementedServer creates the unimplemented server struct
function (g: &Grpc).generate_unimplemented_server(serv_name: string, service: &pb::ServiceDescriptorProto) {
    let server_type = serv_name + "Server"
    g.p("// Unimplemented", server_type, " can be embedded to have forward compatible implementations.")
    g.p("type Unimplemented", server_type, " struct {")
    g.p("}")
    g.p()
    for method in service.method {
        g.generate_server_method_concrete(serv_name, method)
    }
    g.p()
}

// generateServerMethodConcrete returns unimplemented methods which ensure forward compatibility
function (g: &Grpc).generate_server_method_concrete(serv_name: string, method: &pb::MethodDescriptorProto) {
    let header = g.generate_server_signature_with_param_names(serv_name, method)
    g.p("func (*Unimplemented", serv_name, "Server) ", header, " {")
    let mutable nil_arg: string = ""
    if not method.get_server_streaming() and not method.get_client_streaming() {
        nil_arg = "nil, "
    }
    let meth_name = generator::camel_case(method.get_name())
    let status_pkg = (g.gen.add_import(STATUS_PKG_PATH) as string)
    let code_pkg = (g.gen.add_import(CODE_PKG_PATH) as string)
    g.p("return ", nil_arg, status_pkg, ".Errorf(", code_pkg, ".Unimplemented, \"method ", meth_name, " not implemented\")")
    g.p("}")
}

// generateClientSignature returns the client-side signature for a method.
function (g: &Grpc).generate_client_signature(serv_name: string, method: &pb::MethodDescriptorProto) -> string {
    let orig_meth_name = method.get_name()
    let mutable meth_name = generator::camel_case(orig_meth_name)
    if reserved_client_name[meth_name] {
        meth_name += "_"
    }
    let mutable req_arg = ", in *" + g.type_name(method.get_input_type())
    if method.get_client_streaming() {
        req_arg = ""
    }
    let mutable resp_name = "*" + g.type_name(method.get_output_type())
    if method.get_server_streaming() or method.get_client_streaming() {
        resp_name = serv_name + "_" + generator::camel_case(orig_meth_name) + "Client"
    }
    return fmt::sprintf("%s(ctx %s.Context%s, opts ...%s.CallOption) (%s, error)", meth_name, context_pkg, req_arg, grpc_pkg, resp_name)
}

function (g: &Grpc).generate_client_method(serv_name: string, full_serv_name: string, service_desc_var: string, method: &pb::MethodDescriptorProto, desc_expr: string) {
    let sname = fmt::sprintf("/%s/%s", full_serv_name, method.get_name())
    let meth_name = generator::camel_case(method.get_name())
    let in_type = g.type_name(method.get_input_type())
    let out_type = g.type_name(method.get_output_type())
    if method.get_options().get_deprecated() {
        g.p(deprecation_comment)
    }
    g.p("func (c *", unexport(serv_name), "Client) ", g.generate_client_signature(serv_name, method), "{")
    if not method.get_server_streaming() and not method.get_client_streaming() {
        g.p("out := new(", out_type, ")")
        g.p("err := c.cc.Invoke(ctx, \"", sname, "\", in, out, opts...)")
        g.p("if err != nil { return nil, err }")
        g.p("return out, nil")
        g.p("}")
        g.p()
        return
    }
    let stream_type = unexport(serv_name) + meth_name + "Client"
    g.p("stream, err := c.cc.NewStream(ctx, ", desc_expr, ", \"", sname, "\", opts...)")
    g.p("if err != nil { return nil, err }")
    g.p("x := &", stream_type, "{stream}")
    if not method.get_client_streaming() {
        g.p("if err := x.ClientStream.SendMsg(in); err != nil { return nil, err }")
        g.p("if err := x.ClientStream.CloseSend(); err != nil { return nil, err }")
    }
    g.p("return x, nil")
    g.p("}")
    g.p()
    let gen_send = method.get_client_streaming()
    let gen_recv = method.get_server_streaming()
    let gen_close_and_recv = not method.get_server_streaming()
    g.p("type ", serv_name, "_", meth_name, "Client interface {")
    if gen_send {
        g.p("Send(*", in_type, ") error")
    }
    if gen_recv {
        g.p("Recv() (*", out_type, ", error)")
    }
    if gen_close_and_recv {
        g.p("CloseAndRecv() (*", out_type, ", error)")
    }
    g.p(grpc_pkg, ".ClientStream")
    g.p("}")
    g.p()
    g.p("type ", stream_type, " struct {")
    g.p(grpc_pkg, ".ClientStream")
    g.p("}")
    g.p()
    if gen_send {
        g.p("func (x *", stream_type, ") Send(m *", in_type, ") error {")
        g.p("return x.ClientStream.SendMsg(m)")
        g.p("}")
        g.p()
    }
    if gen_recv {
        g.p("func (x *", stream_type, ") Recv() (*", out_type, ", error) {")
        g.p("m := new(", out_type, ")")
        g.p("if err := x.ClientStream.RecvMsg(m); err != nil { return nil, err }")
        g.p("return m, nil")
        g.p("}")
        g.p()
    }
    if gen_close_and_recv {
        g.p("func (x *", stream_type, ") CloseAndRecv() (*", out_type, ", error) {")
        g.p("if err := x.ClientStream.CloseSend(); err != nil { return nil, err }")
        g.p("m := new(", out_type, ")")
        g.p("if err := x.ClientStream.RecvMsg(m); err != nil { return nil, err }")
        g.p("return m, nil")
        g.p("}")
        g.p()
    }
}

// generateServerSignatureWithParamNames returns the server-side signature for a method with parameter names.
function (g: &Grpc).generate_server_signature_with_param_names(serv_name: string, method: &pb::MethodDescriptorProto) -> string {
    let orig_meth_name = method.get_name()
    let mutable meth_name = generator::camel_case(orig_meth_name)
    if reserved_client_name[meth_name] {
        meth_name += "_"
    }
    let mutable req_args: [string] = nil
    let mutable ret = "error"
    if not method.get_server_streaming() and not method.get_client_streaming() {
        req_args = req_args.appending("ctx " + context_pkg + ".Context")
        ret = "(*" + g.type_name(method.get_output_type()) + ", error)"
    }
    if not method.get_client_streaming() {
        req_args = req_args.appending("req *" + g.type_name(method.get_input_type()))
    }
    if method.get_server_streaming() or method.get_client_streaming() {
        req_args = req_args.appending("srv " + serv_name + "_" + generator::camel_case(orig_meth_name) + "Server")
    }
    return meth_name + "(" + strings::join(req_args, ", ") + ") " + ret
}

// generateServerSignature returns the server-side signature for a method.
function (g: &Grpc).generate_server_signature(serv_name: string, method: &pb::MethodDescriptorProto) -> string {
    let orig_meth_name = method.get_name()
    let mutable meth_name = generator::camel_case(orig_meth_name)
    if reserved_client_name[meth_name] {
        meth_name += "_"
    }
    let mutable req_args: [string] = nil
    let mutable ret = "error"
    if not method.get_server_streaming() and not method.get_client_streaming() {
        req_args = req_args.appending(context_pkg + ".Context")
        ret = "(*" + g.type_name(method.get_output_type()) + ", error)"
    }
    if not method.get_client_streaming() {
        req_args = req_args.appending("*" + g.type_name(method.get_input_type()))
    }
    if method.get_server_streaming() or method.get_client_streaming() {
        req_args = req_args.appending(serv_name + "_" + generator::camel_case(orig_meth_name) + "Server")
    }
    return meth_name + "(" + strings::join(req_args, ", ") + ") " + ret
}

function (g: &Grpc).generate_server_method(serv_name: string, full_serv_name: string, method: &pb::MethodDescriptorProto) -> string {
    let meth_name = generator::camel_case(method.get_name())
    let hname = fmt::sprintf("_%s_%s_Handler", serv_name, meth_name)
    let in_type = g.type_name(method.get_input_type())
    let out_type = g.type_name(method.get_output_type())
    if not method.get_server_streaming() and not method.get_client_streaming() {
        g.p("func ", hname, "(srv interface{}, ctx ", context_pkg, ".Context, dec func(interface{}) error, interceptor ", grpc_pkg, ".UnaryServerInterceptor) (interface{}, error) {")
        g.p("in := new(", in_type, ")")
        g.p("if err := dec(in); err != nil { return nil, err }")
        g.p("if interceptor == nil { return srv.(", serv_name, "Server).", meth_name, "(ctx, in) }")
        g.p("info := &", grpc_pkg, ".UnaryServerInfo{")
        g.p("Server: srv,")
        g.p("FullMethod: ", strconv::quote(fmt::sprintf("/%s/%s", full_serv_name, meth_name)), ",")
        g.p("}")
        g.p("handler := func(ctx ", context_pkg, ".Context, req interface{}) (interface{}, error) {")
        g.p("return srv.(", serv_name, "Server).", meth_name, "(ctx, req.(*", in_type, "))")
        g.p("}")
        g.p("return interceptor(ctx, in, info, handler)")
        g.p("}")
        g.p()
        return hname
    }
    let stream_type = unexport(serv_name) + meth_name + "Server"
    g.p("func ", hname, "(srv interface{}, stream ", grpc_pkg, ".ServerStream) error {")
    if not method.get_client_streaming() {
        g.p("m := new(", in_type, ")")
        g.p("if err := stream.RecvMsg(m); err != nil { return err }")
        g.p("return srv.(", serv_name, "Server).", meth_name, "(m, &", stream_type, "{stream})")
    } else {
        g.p("return srv.(", serv_name, "Server).", meth_name, "(&", stream_type, "{stream})")
    }
    g.p("}")
    g.p()
    let gen_send = method.get_server_streaming()
    let gen_send_and_close = not method.get_server_streaming()
    let gen_recv = method.get_client_streaming()
    g.p("type ", serv_name, "_", meth_name, "Server interface {")
    if gen_send {
        g.p("Send(*", out_type, ") error")
    }
    if gen_send_and_close {
        g.p("SendAndClose(*", out_type, ") error")
    }
    if gen_recv {
        g.p("Recv() (*", in_type, ", error)")
    }
    g.p(grpc_pkg, ".ServerStream")
    g.p("}")
    g.p()
    g.p("type ", stream_type, " struct {")
    g.p(grpc_pkg, ".ServerStream")
    g.p("}")
    g.p()
    if gen_send {
        g.p("func (x *", stream_type, ") Send(m *", out_type, ") error {")
        g.p("return x.ServerStream.SendMsg(m)")
        g.p("}")
        g.p()
    }
    if gen_send_and_close {
        g.p("func (x *", stream_type, ") SendAndClose(m *", out_type, ") error {")
        g.p("return x.ServerStream.SendMsg(m)")
        g.p("}")
        g.p()
    }
    if gen_recv {
        g.p("func (x *", stream_type, ") Recv() (*", in_type, ", error) {")
        g.p("m := new(", in_type, ")")
        g.p("if err := x.ServerStream.RecvMsg(m); err != nil { return nil, err }")
        g.p("return m, nil")
        g.p("}")
        g.p()
    }
    return hname
}
