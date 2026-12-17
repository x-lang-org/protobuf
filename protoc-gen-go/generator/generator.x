// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package generator is deprecated.
//
// This package is excluded from the Go protocol buffer compatibility guarantee
// and may be deleted at some point in the future.
//
// Deprecated: Use the "google.golang.org/protobuf/compiler/protogen" package
// instead to write protoc plugins in Go.

module generator

import bufio
import bytes
import compress.gzip
import crypto.sha256
import encoding.hex
import fmt
import x.ast
import x.build
import x.parser
import x.printer
import x.token
import log
import os
import path
import sort
import strconv
import strings
import unicode
import unicode.utf8
import "github.com/golang/protobuf/proto"
import "github.com/golang/protobuf/protoc-gen-go/generator/internal/remap"
import "github.com/golang/protobuf/protoc-gen-go/descriptor"
import "github.com/golang/protobuf/protoc-gen-go/plugin" as plugin

function init() {
    fmt::fprint(os::stderr, "WARNING: Package \"github.com/golang/protobuf/protoc-gen-go/generator\" is deprecated.\n" + "\tA future release of golang/protobuf will delete this package,\n" + "\twhich has long been excluded from the compatibility promise.\n\n")
}

// generatedCodeVersion indicates a version of the generated code.
// It is incremented whenever an incompatibility between the generated code and
// proto package is introduced; the generated code references
// a constant, proto.ProtoPackageIsVersionN (where N is generatedCodeVersion).
const GENERATED_CODE_VERSION = 3

// A Plugin provides functionality to add to the output during Go code generation,
// such as to produce RPC stubs.
export interface Plugin {
    function name() -> string
    function init(g: &Generator)
    function generate(file: &FileDescriptor)
    function generate_imports(file: &FileDescriptor)
}

let mutable plugins: [Plugin]

// RegisterPlugin installs a (second-order) plugin to be run when the Go output is generated.
// It is typically called during initialization.
export function register_plugin(p: Plugin) {
    plugins = plugins.appending(p)
}

// A GoImportPath is the import path of a Go package. e.g., "google.golang.org/genproto/protobuf".
export type GoImportPath = string

export function (p: GoImportPath).string() -> string {
    return strconv::quote((p as string))
}

// A GoPackageName is the name of a Go package. e.g., "protobuf".
export type GoPackageName = string

// The file and package name method are common to messages and enums.
struct Common {
    file_field: &FileDescriptor,
}

// GoImportPath is the import path of the Go package containing the type.
export function (c: &Common).go_import_path() -> GoImportPath {
    return c.file_field.import_path
}

export function (c: &Common).file() -> &FileDescriptor {
    return c.file_field
}

function file_is_proto3(file: &descriptor::FileDescriptorProto) -> boolean {
    return file.get_syntax() == "proto3"
}

function (c: &Common).proto3() -> boolean {
    return file_is_proto3(c.file_field.FileDescriptorProto)
}

// Descriptor represents a protocol buffer message.
export struct Descriptor {
    private Common,
    export &descriptor::DescriptorProto,
    parent: &Descriptor,
    nested: [&Descriptor],
    enums: [&EnumDescriptor],
    ext: [&ExtensionDescriptor],
    typename: [string],
    index: integer,
    path: string,
    group: boolean,
}

// TypeName returns the elements of the dotted type name.
// The package name is not part of this name.
export function (mutable d: &Descriptor).type_name() -> [string] {
    if d.typename != nil {
        return d.typename
    }
    let mutable n = 0
    {
        let mutable parent = d
        while parent != nil {
            n += 1
            parent = parent.parent
        }
    }
    let mutable s = ([string])::with_length(n)
    {
        let mutable parent_1 = d
        while parent_1 != nil {
            n -= 1
            s[n] = parent_1.get_name()
            parent_1 = parent_1.parent
        }
    }
    d.typename = s
    return s
}

// EnumDescriptor describes an enum. If it's at top level, its parent will be nil.
// Otherwise it will be the descriptor of the message in which it is defined.
export struct EnumDescriptor {
    private Common,
    export &descriptor::EnumDescriptorProto,
    parent: &Descriptor,
    typename: [string],
    index: integer,
    path: string,
}

// TypeName returns the elements of the dotted type name.
// The package name is not part of this name.
export function (mutable e: &EnumDescriptor).type_name() -> [string] {
    let mutable s: [string] = nil
    _ = s
    if e.typename != nil {
        return e.typename
    }
    let name = e.get_name()
    if e.parent == nil {
        s = ([string])::with_length(1)
    } else {
        let pname = e.parent.type_name()
        s = ([string])::with_length(pname.length() + 1)
        s.copy_from(pname)
    }
    s[s.length() - 1] = name
    e.typename = s
    return s
}

// Everything but the last element of the full type name, CamelCased.
// The values of type Foo.Bar are call Foo_value1... not Foo_Bar_value1... .
function (e: &EnumDescriptor).prefix() -> string {
    if e.parent == nil {
        return camel_case(*e.name) + "_"
    }
    let type_name = e.type_name()
    return camel_case_slice(type_name[0..<type_name.length() - 1]) + "_"
}

// The integer value of the named constant in this enumerated type.
function (e: &EnumDescriptor).integer_value_as_string(name: string) -> string {
    for c in e.value {
        if c.get_name() == name {
            return fmt::sprint(c.get_number())
        }
    }
    log::fatal("cannot find value for enum constant")
    return ""
}

// ExtensionDescriptor describes an extension. If it's at top level, its parent will be nil.
// Otherwise it will be the descriptor of the message in which it is defined.
export struct ExtensionDescriptor {
    private Common,
    export &descriptor::FieldDescriptorProto,
    parent: &Descriptor,
}

// TypeName returns the elements of the dotted type name.
// The package name is not part of this name.
export function (e: &ExtensionDescriptor).type_name() -> [string] {
    let mutable s: [string] = nil
    _ = s
    let name = e.get_name()
    if e.parent == nil {
        s = ([string])::with_length(1)
    } else {
        let pname = e.parent.type_name()
        s = ([string])::with_length(pname.length() + 1)
        s.copy_from(pname)
    }
    s[s.length() - 1] = name
    return s
}

// DescName returns the variable name used for the generated descriptor.
export function (e: &ExtensionDescriptor).desc_name() -> string {
    let mutable type_name = e.type_name()
    for (i, s) in type_name {
        type_name[i] = camel_case(s)
    }
    return "E_" + strings::join(type_name, "_")
}

// ImportedDescriptor describes a type that has been publicly imported from another file.
export struct ImportedDescriptor {
    private Common,
    o: Object,
}

export function (id: &ImportedDescriptor).type_name() -> [string] {
    return id.o.type_name()
}

// FileDescriptor describes an protocol buffer descriptor file (.proto).
// It includes slices of all the messages and enums defined within it.
// Those slices are constructed by WrapTypes.
export struct FileDescriptor {
    export &descriptor::FileDescriptorProto,
    desc: [&Descriptor],
    enum: [&EnumDescriptor],
    ext: [&ExtensionDescriptor],
    imp: [&ImportedDescriptor],
    comments: {string: &descriptor::SourceCodeInfo_Location},
    exported: {Object: [Symbol]},
    import_path: GoImportPath,
    package_name: GoPackageName,
    proto3: boolean,
}

// VarName is the variable name we'll use in the generated code to refer
// to the compressed bytes of this descriptor. It is not exported, so
// it is only valid inside the generated package.
export function (d: &FileDescriptor).var_name() -> string {
    let h = sha256::sum256((d.get_name() as [byte]))
    return fmt::sprintf("fileDescriptor_%s", hex::encode_to_string(h[..<8]))
}

// goPackageOption interprets the file's go_package option.
// If there is no go_package, it returns ("", "", false).
// If there's a simple name, it returns ("", pkg, true).
// If the option implies an import path, it returns (impPath, pkg, true).
function (d: &FileDescriptor).go_package_option() -> (GoImportPath, GoPackageName, boolean) {
    let opt = d.get_options().get_go_package()
    if opt == "" {
        return ("", "", false)
    }
    let sc = strings::index(opt, ";")
    if sc >= 0 {
        return ((opt[..<sc] as GoImportPath), clean_package_name(opt[sc + 1..]), true)
    }
    let slash = strings::last_index(opt, "/")
    if slash >= 0 {
        return ((opt as GoImportPath), clean_package_name(opt[slash + 1..]), true)
    }
    return ("", clean_package_name(opt), true)
}

// goFileName returns the output name for the generated Go file.
function (d: &FileDescriptor).go_file_name(path_type: PathType) -> string {
    let mutable name = *d.name
    {
        let ext = path::ext(name)
        if (ext == ".proto") or (ext == ".protodevel") {
            name = name[..<name.length() - ext.length()]
        }
    }
    name += ".pb.go"
    if path_type == PATH_TYPE_SOURCE_RELATIVE {
        return name
    }
    {
        let (imp_path, _, ok) = d.go_package_option()
        if ok and (imp_path != "") {
            (_, name) = path::split(name)
            name = path::join((imp_path as string), name)
            return name
        }
    }
    return name
}

function (mutable d: &FileDescriptor).add_export(obj: Object, sym: Symbol) {
    d.exported[obj] = d.exported[obj].appending(sym)
}

// symbol is an interface representing an exported Go symbol.
interface Symbol {
    function generate_alias(g: &Generator, filename: string, pkg: GoPackageName)
}

struct MessageSymbol {
    sym: string,
    has_extensions: boolean,
    is_message_set: boolean,
    oneof_types: [string],
}

struct GetterSymbol {
    name: string,
    typ: string,
    type_name: string,
    gen_type: boolean,
}

export function (ms: &MessageSymbol).generate_alias(g: &Generator, filename: string, pkg: GoPackageName) {
    g.p("// ", ms.sym, " from public import ", filename)
    g.p("type ", ms.sym, " = ", pkg, ".", ms.sym)
    for name in ms.oneof_types {
        g.p("type ", name, " = ", pkg, ".", name)
    }
}

struct EnumSymbol {
    name: string,
    proto3: boolean,
}

export function (es: EnumSymbol).generate_alias(g: &Generator, filename: string, pkg: GoPackageName) {
    let s = es.name
    g.p("// ", s, " from public import ", filename)
    g.p("type ", s, " = ", pkg, ".", s)
    g.p("var ", s, "_name = ", pkg, ".", s, "_name")
    g.p("var ", s, "_value = ", pkg, ".", s, "_value")
}

struct ConstOrVarSymbol {
    sym: string,
    typ: string,
    cast: string,
}

export function (cs: ConstOrVarSymbol).generate_alias(g: &Generator, filename: string, pkg: GoPackageName) {
    let mutable v = (pkg as string) + "." + cs.sym
    if cs.cast != "" {
        v = cs.cast + "(" + v + ")"
    }
    g.p(cs.typ, " ", cs.sym, " = ", v)
}

// Object is an interface abstracting the abilities shared by enums, messages, extensions and imported objects.
export interface Object {
    function go_import_path() -> GoImportPath
    function type_name() -> [string]
    function file() -> &FileDescriptor
}

// Generator is the type whose methods generate the output, stored in the associated response structure.
export struct Generator {
    export &bytes::Buffer,
    export request: &plugin::CodeGeneratorRequest `json:"Request"`,
    export response: &plugin::CodeGeneratorResponse `json:"Response"`,
    export param: {string: string} `json:"Param"`,
    export package_import_path: string `json:"PackageImportPath"`,
    export import_prefix: string `json:"ImportPrefix"`,
    export import_map: {string: string} `json:"ImportMap"`,
    export pkg: {string: string} `json:"Pkg"`,
    output_import_path: GoImportPath,
    all_files: [&FileDescriptor],
    all_files_by_name: {string: &FileDescriptor},
    gen_files: [&FileDescriptor],
    file: &FileDescriptor,
    package_names: {GoImportPath: GoPackageName},
    used_packages: {GoImportPath: boolean},
    used_package_names: {GoPackageName: boolean},
    added_imports: {GoImportPath: boolean},
    type_name_to_object: {string: Object},
    init: [string],
    indent: string,
    path_type: PathType,
    write_output: boolean,
    annotate_code: boolean,
    annotations: [&descriptor::GeneratedCodeInfo_Annotation],
}

type PathType = integer

const PATH_TYPE_IMPORT: PathType = 0
const PATH_TYPE_SOURCE_RELATIVE: PathType = 1

// New creates a new generator and allocates the request and response protobufs.
export function new() -> &Generator {
    let mutable g = &Generator {}
    g.Buffer = &bytes::Buffer {}
    g.request = &plugin::CodeGeneratorRequest {}
    g.response = &plugin::CodeGeneratorResponse {}
    return g
}

// Error reports a problem, including an error, and exits the program.
export function (g: &Generator).error(err: Error, msgs: [string]...) {
    let s = strings::join(msgs, " ") + ":" + err.error()
    log::print("protoc-gen-go: error:", s)
    os::exit(1)
}

// Fail reports a problem and exits the program.
export function (g: &Generator).fail(msgs: [string]...) {
    let s = strings::join(msgs, " ")
    log::print("protoc-gen-go: error:", s)
    os::exit(1)
}

// CommandLineParameters breaks the comma-separated list of key=value pairs
// in the parameter (a member of the request protobuf) into a key/value map.
// It then sets file name mappings defined by those entries.
export function (mutable g: &Generator).command_line_parameters(parameter: string) {
    g.param = ({string: string})::new()
    for p in strings::split(parameter, ",") {
        {
            let i = strings::index(p, "=")
            if i < 0 {
                g.param[p] = ""
            } else {
                g.param[p[0..<i]] = p[i + 1..]
            }
        }
    }
    g.import_map = ({string: string})::new()
    let mutable plugin_list = "none"
    for (k, v) in g.param {
        when k is {
            "import_prefix" => {
                g.import_prefix = v
            }
            "import_path" => {
                g.package_import_path = v
            }
            "paths" => {
                when v is {
                    "import" => {
                        g.path_type = PATH_TYPE_IMPORT
                    }
                    "source_relative" => {
                        g.path_type = PATH_TYPE_SOURCE_RELATIVE
                    }
                    _ => {
                        g.fail(fmt::sprintf("Unknown path type %q: want \"import\" or \"source_relative\".", v))
                    }
                }
            }
            "plugins" => {
                plugin_list = v
            }
            "annotate_code" => {
                if v == "true" {
                    g.annotate_code = true
                }
            }
            _ => {
                if (k.length() > 0) and (k[0] == 'M') {
                    g.import_map[k[1..]] = v
                }
            }
        }
    }
    if plugin_list != "" {
        let mutable enabled = ({string: boolean})::new()
        for name in strings::split(plugin_list, "+") {
            enabled[name] = true
        }
        let mutable nplugins: [Plugin] = nil
        for p_1 in plugins {
            if enabled[p_1.name()] {
                nplugins = nplugins.appending(p_1)
            }
        }
        plugins = nplugins
    }
}

// DefaultPackageName returns the package name printed for the object.
// If its file is in a different package, it returns the package name we're using for this file, plus ".".
// Otherwise it returns the empty string.
export function (g: &Generator).default_package_name(obj: Object) -> string {
    let import_path = obj.go_import_path()
    if import_path == g.output_import_path {
        return ""
    }
    return (g.go_package_name(import_path) as string) + "."
}

// GoPackageName returns the name used for a package.
export function (mutable g: &Generator).go_package_name(import_path: GoImportPath) -> GoPackageName {
    {
        let (mutable name, ok) = g.package_names[import_path]
        if ok {
            return name
        }
    }
    let mutable name_1 = clean_package_name(base_name((import_path as string)))
    {
        let (mutable i, orig) = (1, name_1)
        while g.used_package_names[name_1] or is_go_predeclared_identifier[(name_1 as string)] {
            name_1 = orig + (strconv::itoa(i) as GoPackageName)
            i += 1
        }
    }
    g.package_names[import_path] = name_1
    g.used_package_names[name_1] = true
    return name_1
}

// AddImport adds a package to the generated file's import section.
// It returns the name used for the package.
export function (mutable g: &Generator).add_import(import_path: GoImportPath) -> GoPackageName {
    g.added_imports[import_path] = true
    return g.go_package_name(import_path)
}

let mutable global_package_names = ({GoPackageName: boolean}) { "fmt": true, "math": true, "proto": true }

// Create and remember a guaranteed unique package name. Pkg is the candidate name.
// The FileDescriptor parameter is unused.
export function register_unique_package_name(pkg: string, f: &FileDescriptor) -> string {
    let mutable name = clean_package_name(pkg)
    {
        let (mutable i, orig) = (1, name)
        while global_package_names[name] {
            name = orig + (strconv::itoa(i) as GoPackageName)
            i += 1
        }
    }
    global_package_names[name] = true
    return (name as string)
}

let is_go_keyword = ({string: boolean}) { "break": true, "case": true, "chan": true, "const": true, "continue": true, "default": true, "else": true, "defer": true, "fallthrough": true, "for": true, "func": true, "go": true, "goto": true, "if": true, "import": true, "interface": true, "map": true, "package": true, "range": true, "return": true, "select": true, "struct": true, "switch": true, "type": true, "var": true }

let is_go_predeclared_identifier = ({string: boolean}) { "append": true, "bool": true, "byte": true, "cap": true, "close": true, "complex": true, "complex128": true, "complex64": true, "copy": true, "delete": true, "error": true, "false": true, "float32": true, "float64": true, "imag": true, "int": true, "int16": true, "int32": true, "int64": true, "int8": true, "iota": true, "len": true, "make": true, "new": true, "nil": true, "panic": true, "print": true, "println": true, "real": true, "recover": true, "rune": true, "string": true, "true": true, "uint": true, "uint16": true, "uint32": true, "uint64": true, "uint8": true, "uintptr": true }

function clean_package_name(mutable name: string) -> GoPackageName {
    name = strings::map(bad_to_underscore, name)
    if is_go_keyword[name] {
        name = "_" + name
    }
    {
        let (r, _) = utf8::decode_rune_in_string(name)
        if unicode::is_digit(r) {
            name = "_" + name
        }
    }
    return (name as GoPackageName)
}

// defaultGoPackage returns the package name to use,
// derived from the import path of the package we're building code for.
function (g: &Generator).default_go_package() -> GoPackageName {
    let mutable p = g.package_import_path
    {
        let i = strings::last_index(p, "/")
        if i >= 0 {
            p = p[i + 1..]
        }
    }
    return clean_package_name(p)
}

// SetPackageNames sets the package name for this run.
// The package name must agree across all files being generated.
// It also defines unique package names for all imported files.
export function (mutable g: &Generator).set_package_names() {
    g.output_import_path = g.gen_files[0].import_path
    let mutable default_package_names = ({GoImportPath: GoPackageName})::new()
    for f in g.gen_files {
        {
            let (_, p, ok) = f.go_package_option()
            if ok {
                default_package_names[f.import_path] = p
            }
        }
    }
    for f_1 in g.gen_files {
        {
            let (_, p_1, ok_1) = f_1.go_package_option()
            if ok_1 {
                f_1.package_name = p_1
            } else {
                {
                    let (p_2, ok_2) = default_package_names[f_1.import_path]
                    if ok_2 {
                        f_1.package_name = p_2
                    } else {
                        {
                            let p_3 = g.default_go_package()
                            if p_3 != "" {
                                f_1.package_name = p_3
                            } else {
                                {
                                    let p_4 = f_1.get_package()
                                    if p_4 != "" {
                                        f_1.package_name = clean_package_name(p_4)
                                    } else {
                                        f_1.package_name = clean_package_name(base_name(f_1.get_name()))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    for f_2 in g.gen_files[1..] {
        {
            let (a, b) = (g.gen_files[0].import_path, f_2.import_path)
            if a != b {
                g.fail(fmt::sprintf("inconsistent package import paths: %v, %v", a, b))
            }
        }
        {
            let (a_1, b_1) = (g.gen_files[0].package_name, f_2.package_name)
            if a_1 != b_1 {
                g.fail(fmt::sprintf("inconsistent package names: %v, %v", a_1, b_1))
            }
        }
    }
    g.pkg = ({string: string}) { "fmt": "fmt", "math": "math", "proto": "proto" }
}

// WrapTypes walks the incoming data, wrapping DescriptorProtos, EnumDescriptorProtos
// and FileDescriptorProtos into file-referenced objects within the Generator.
// It also creates the list of files to generate and so should be called before GenerateAllFiles.
export function (mutable g: &Generator).wrap_types() {
    g.all_files = ([&FileDescriptor])::with_capacity(g.request.proto_file.length())
    g.all_files_by_name = ({string: &FileDescriptor})::new()
    let mutable gen_file_names = ({string: boolean})::new()
    for n in g.request.file_to_generate {
        gen_file_names[n] = true
    }
    for f in g.request.proto_file {
        let mutable fd = &FileDescriptor { FileDescriptorProto: f, exported: ({Object: [Symbol]})::new(), proto3: file_is_proto3(f) }
        {
            let (substitution, ok) = g.import_map[f.get_name()]
            if ok {
                fd.import_path = (substitution as GoImportPath)
            } else if gen_file_names[f.get_name()] and (g.package_import_path != "") {
                fd.import_path = (g.package_import_path as GoImportPath)
            } else {
                {
                    let (p, _, _) = fd.go_package_option()
                    if p != "" {
                        fd.import_path = p
                    } else {
                        fd.import_path = (path::dir(f.get_name()) as GoImportPath)
                    }
                }
            }
        }
        fd.desc = wrap_descriptors(fd)
        g.build_nested_descriptors(fd.desc)
        fd.enum = wrap_enum_descriptors(fd, fd.desc)
        g.build_nested_enums(fd.desc, fd.enum)
        fd.ext = wrap_extensions(fd)
        extract_comments(fd)
        g.all_files = g.all_files.appending(fd)
        g.all_files_by_name[f.get_name()] = fd
    }
    for fd_1 in g.all_files {
        fd_1.imp = wrap_imported(fd_1, g)
    }
    g.gen_files = ([&FileDescriptor])::with_capacity(g.request.file_to_generate.length())
    for file_name in g.request.file_to_generate {
        let mutable fd_2 = g.all_files_by_name[file_name]
        if fd_2 == nil {
            g.fail("could not find file named", file_name)
        }
        g.gen_files = g.gen_files.appending(fd_2)
    }
}

// Scan the descriptors in this file.  For each one, build the slice of nested descriptors
function (g: &Generator).build_nested_descriptors(descs: [&Descriptor]) {
    for desc in descs {
        if desc.nested_type.length() != 0 {
            for nest in descs {
                if nest.parent == desc {
                    desc.nested = desc.nested.appending(nest)
                }
            }
            if desc.nested.length() != desc.nested_type.length() {
                g.fail("internal error: nesting failure for", desc.get_name())
            }
        }
    }
}

function (g: &Generator).build_nested_enums(descs: [&Descriptor], enums: [&EnumDescriptor]) {
    for desc in descs {
        if desc.enum_type.length() != 0 {
            for enum in enums {
                if enum.parent == desc {
                    desc.enums = desc.enums.appending(enum)
                }
            }
            if desc.enums.length() != desc.enum_type.length() {
                g.fail("internal error: enum nesting failure for", desc.get_name())
            }
        }
    }
}

// Construct the Descriptor
function new_descriptor(desc: &descriptor::DescriptorProto, parent: &Descriptor, file: &FileDescriptor, index: integer) -> &Descriptor {
    let mutable d = &Descriptor { Common: Common { file_field: file }, DescriptorProto: desc, parent: parent, index: index }
    if parent == nil {
        d.path = fmt::sprintf("%d,%d", MESSAGE_PATH, index)
    } else {
        d.path = fmt::sprintf("%s,%d,%d", parent.path, MESSAGE_MESSAGE_PATH, index)
    }
    if parent != nil {
        let mutable parts = d.type_name()
        if file.package != nil {
            parts = ([string]) { *file.package }.extend(parts)
        }
        let exp = "." + strings::join(parts, ".")
        for field in parent.field {
            if (field.get_type() == descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_GROUP) and (field.get_type_name() == exp) {
                d.group = true
                break
            }
        }
    }
    for field_1 in desc.extension {
        d.ext = d.ext.appending(&ExtensionDescriptor { Common: Common { file_field: file }, FieldDescriptorProto: field_1, parent: d })
    }
    return d
}

// Return a slice of all the Descriptors defined within this file
function wrap_descriptors(file: &FileDescriptor) -> [&Descriptor] {
    let mutable sl = ([&Descriptor])::with_capacity(file.message_type.length() + 10)
    for (i, desc) in file.message_type {
        sl = wrap_this_descriptor(sl, desc, nil, file, i)
    }
    return sl
}

// Wrap this Descriptor, recursively
function wrap_this_descriptor(mutable sl: [&Descriptor], desc: &descriptor::DescriptorProto, parent: &Descriptor, file: &FileDescriptor, index: integer) -> [&Descriptor] {
    sl = sl.appending(new_descriptor(desc, parent, file, index))
    let me = sl[sl.length() - 1]
    for (i, nested) in desc.nested_type {
        sl = wrap_this_descriptor(sl, nested, me, file, i)
    }
    return sl
}

// Construct the EnumDescriptor
function new_enum_descriptor(desc: &descriptor::EnumDescriptorProto, parent: &Descriptor, file: &FileDescriptor, index: integer) -> &EnumDescriptor {
    let mutable ed = &EnumDescriptor { Common: Common { file_field: file }, EnumDescriptorProto: desc, parent: parent, index: index }
    if parent == nil {
        ed.path = fmt::sprintf("%d,%d", ENUM_PATH, index)
    } else {
        ed.path = fmt::sprintf("%s,%d,%d", parent.path, MESSAGE_ENUM_PATH, index)
    }
    return ed
}

// Return a slice of all the EnumDescriptors defined within this file
function wrap_enum_descriptors(file: &FileDescriptor, descs: [&Descriptor]) -> [&EnumDescriptor] {
    let mutable sl = ([&EnumDescriptor])::with_capacity(file.enum_type.length() + 10)
    for (i, enum) in file.enum_type {
        sl = sl.appending(new_enum_descriptor(enum, nil, file, i))
    }
    for nested in descs {
        for (i_1, enum_1) in nested.enum_type {
            sl = sl.appending(new_enum_descriptor(enum_1, nested, file, i_1))
        }
    }
    return sl
}

// Return a slice of all the top-level ExtensionDescriptors defined within this file.
function wrap_extensions(file: &FileDescriptor) -> [&ExtensionDescriptor] {
    let mutable sl: [&ExtensionDescriptor] = nil
    for field in file.extension {
        sl = sl.appending(&ExtensionDescriptor { Common: Common { file_field: file }, FieldDescriptorProto: field, parent: nil })
    }
    return sl
}

// Return a slice of all the types that are publicly imported into this file.
function wrap_imported(file: &FileDescriptor, g: &Generator) -> [&ImportedDescriptor] {
    let mutable sl: [&ImportedDescriptor] = nil
    _ = sl
    for index in file.public_dependency {
        let df = g.file_by_name(file.dependency[index])
        for d in df.desc {
            if d.get_options().get_map_entry() {
                continue
            }
            sl = sl.appending(&ImportedDescriptor { Common: Common { file_field: file }, o: d })
        }
        for e in df.enum {
            sl = sl.appending(&ImportedDescriptor { Common: Common { file_field: file }, o: e })
        }
        for ext in df.ext {
            sl = sl.appending(&ImportedDescriptor { Common: Common { file_field: file }, o: ext })
        }
    }
    return sl
}

function extract_comments(mutable file: &FileDescriptor) {
    file.comments = ({string: &descriptor::SourceCodeInfo_Location})::new()
    for loc in file.get_source_code_info().get_location() {
        if loc.leading_comments == nil {
            continue
        }
        let mutable p: [string] = nil
        for n in loc.path {
            p = p.appending(strconv::itoa((n as integer)))
        }
        file.comments[strings::join(p, ",")] = loc
    }
}

// BuildTypeNameMap builds the map from fully qualified type names to objects.
// The key names for the map come from the input data, which puts a period at the beginning.
// It should be called after SetPackageNames and before GenerateAllFiles.
export function (mutable g: &Generator).build_type_name_map() {
    g.type_name_to_object = ({string: Object})::new()
    for f in g.all_files {
        let mutable dotted_pkg = "." + f.get_package()
        if dotted_pkg != "." {
            dotted_pkg += "."
        }
        for enum in f.enum {
            let name = dotted_pkg + dotted_slice(enum.type_name())
            g.type_name_to_object[name] = enum
        }
        for desc in f.desc {
            let name_1 = dotted_pkg + dotted_slice(desc.type_name())
            g.type_name_to_object[name_1] = desc
        }
    }
}

// ObjectNamed, given a fully-qualified input type name as it appears in the input data,
// returns the descriptor for the message or enum with that name.
export function (g: &Generator).object_named(type_name: string) -> Object {
    let (o, ok) = g.type_name_to_object[type_name]
    if not ok {
        g.fail("can't find object with type", type_name)
    }
    return o
}

// AnnotatedAtoms is a list of atoms (as consumed by P) that records the file name and proto AST path from which they originated.
export struct AnnotatedAtoms {
    source: string,
    path: string,
    atoms: [any],
}

// Annotate records the file name and proto AST path of a list of atoms
// so that a later call to P can emit a link from each atom to its origin.
export function annotate(file: &FileDescriptor, path_1: string, atoms: [any]...) -> &AnnotatedAtoms {
    return &AnnotatedAtoms { source: *file.name, path: path_1, atoms: atoms }
}

// printAtom prints the (atomic, non-annotation) argument to the generated output.
function (g: &Generator).print_atom(v: any) {
    when v is {
        string as v_1 => {
            g.write_string(v_1)
        }
        &string as v_1 => {
            g.write_string(*v_1)
        }
        boolean as v_1 => {
            fmt::fprint(g, v_1)
        }
        &boolean as v_1 => {
            fmt::fprint(g, *v_1)
        }
        integer as v_1 => {
            fmt::fprint(g, v_1)
        }
        &int32 as v_1 => {
            fmt::fprint(g, *v_1)
        }
        &int64 as v_1 => {
            fmt::fprint(g, *v_1)
        }
        float as v_1 => {
            fmt::fprint(g, v_1)
        }
        &float as v_1 => {
            fmt::fprint(g, *v_1)
        }
        GoPackageName as v_1 => {
            g.write_string((v_1 as string))
        }
        GoImportPath as v_1 => {
            g.write_string(strconv::quote((v_1 as string)))
        }
        _ => {
            let v_1 = v
            g.fail(fmt::sprintf("unknown type in printer: %T", v_1))
        }
    }
}

// P prints the arguments to the generated output.  It handles strings and int32s, plus
// handling indirections because they may be *string, etc.  Any inputs of type AnnotatedAtoms may emit
// annotations in a .meta file in addition to outputting the atoms themselves (if g.annotateCode
// is true).
export function (mutable g: &Generator).p(str: [any]...) {
    if not g.write_output {
        return
    }
    g.write_string(g.indent)
    for v in str {
        when v is {
            &AnnotatedAtoms as v_1 => {
                let begin = (g.len() as int32)
                for v_2 in v_1.atoms {
                    g.print_atom(v_2)
                }
                if g.annotate_code {
                    let end = (g.len() as int32)
                    let mutable path_1: [int32] = nil
                    for token_1 in strings::split(v_1.path, ",") {
                        let (val, err) = strconv::parse_int(token_1, 10, 32)
                        if err != nil {
                            g.fail("could not parse proto AST path: ", err.error())
                        }
                        path_1 = path_1.appending((val as int32))
                    }
                    g.annotations = g.annotations.appending(&descriptor::GeneratedCodeInfo_Annotation { path: path_1, source_file: &v_1.source, begin: &begin, end: &end })
                }
            }
            _ => {
                let v_1 = v
                g.print_atom(v_1)
            }
        }
    }
    g.write_byte('\n')
}

// addInitf stores the given statement to be printed inside the file's init function.
// The statement is given as a format specifier and arguments.
function (mutable g: &Generator).add_initf(stmt: string, a: [any]...) {
    g.init = g.init.appending(fmt::sprintf(stmt, a...))
}

// In Indents the output one tab stop.
export function (mutable g: &Generator).in() {
    g.indent += "\t"
}

// Out unindents the output one tab stop.
export function (mutable g: &Generator).out() {
    if g.indent.length() > 0 {
        g.indent = g.indent[1..]
    }
}

// GenerateAllFiles generates the output for all the files we're outputting.
export function (mutable g: &Generator).generate_all_files() {
    for p in plugins {
        p.init(g)
    }
    let mutable gen_file_map = ({&FileDescriptor: boolean})::new()
    for file in g.gen_files {
        gen_file_map[file] = true
    }
    for file_1 in g.all_files {
        g.reset()
        g.annotations = nil
        g.write_output = gen_file_map[file_1]
        g.generate_1(file_1)
        if not g.write_output {
            continue
        }
        let fname = file_1.go_file_name(g.path_type)
        g.response.file = g.response.file.appending(&plugin::CodeGeneratorResponse_File { name: proto::string_val(fname), content: proto::string_val(g.string()) })
        if g.annotate_code {
            g.response.file = g.response.file.appending(&plugin::CodeGeneratorResponse_File { name: proto::string_val(file_1.go_file_name(g.path_type) + ".meta"), content: proto::string_val(proto::compact_text_string(&descriptor::GeneratedCodeInfo { annotation: g.annotations })) })
        }
    }
}

// Run all the plugins associated with the file.
function (g: &Generator).run_plugins(file: &FileDescriptor) {
    for p in plugins {
        p.generate(file)
    }
}

// Fill the response protocol buffer with the generated output for all the files we're
// supposed to generate.
function (mutable g: &Generator).generate_1(file: &FileDescriptor) {
    g.file = file
    g.used_packages = ({GoImportPath: boolean})::new()
    g.package_names = ({GoImportPath: GoPackageName})::new()
    g.used_package_names = ({GoPackageName: boolean})::new()
    g.added_imports = ({GoImportPath: boolean})::new()
    for name in global_package_names.keys() {
        g.used_package_names[name] = true
    }
    g.p("// This is a compile-time assertion to ensure that this generated file")
    g.p("// is compatible with the proto package it is being compiled against.")
    g.p("// A compilation error at this line likely means your copy of the")
    g.p("// proto package needs to be updated.")
    g.p("const _ = ", g.pkg["proto"], ".ProtoPackageIsVersion", GENERATED_CODE_VERSION, " // please upgrade the proto package")
    g.p()
    for td in g.file.imp {
        g.generate_imported(td)
    }
    for enum in g.file.enum {
        g.generate_enum(enum)
    }
    for desc in g.file.desc {
        if desc.get_options().get_map_entry() {
            continue
        }
        g.generate_message(desc)
    }
    for ext in g.file.ext {
        g.generate_extension(ext)
    }
    g.generate_init_function()
    g.generate_file_descriptor(file)
    g.run_plugins(file)
    let rem = g.Buffer
    let rem_anno = g.annotations
    g.Buffer = &bytes::Buffer {}
    g.annotations = nil
    g.generate_header()
    g.generate_imports_1()
    if not g.write_output {
        return
    }
    for anno in rem_anno {
        *anno.begin += (g.len() as int32)
        *anno.end += (g.len() as int32)
        g.annotations = g.annotations.appending(anno)
    }
    g.write(rem.bytes())
    let fset = token::new_file_set()
    let mutable original = g.bytes()
    if g.annotate_code {
        original = (nil as [byte]).extend(original)
    }
    let (file_ast, mutable err) = parser::parse_file(fset, "", original, parser::PARSE_COMMENTS)
    if err != nil {
        let src: bytes::Buffer = bytes::Buffer {}
        let s = bufio::new_scanner(bytes::new_reader(original))
        {
            let mutable line = 1
            while s.scan() {
                fmt::fprintf(&src, "%5d\t%s\n", line, s.bytes())
                line += 1
            }
        }
        g.fail("bad Go source code was generated:", err.error(), "\n" + src.string())
    }
    ast::sort_imports(fset, file_ast)
    g.reset()
    err = ((function() -> &printer::Config { let mutable v = printer::Config { mode: printer::TAB_INDENT | printer::USE_SPACES, tabwidth: 8 }; return &v })()).fprint(g, fset, file_ast)
    if err != nil {
        g.fail("generated Go source code could not be reformatted:", err.error())
    }
    if g.annotate_code {
        let (m, mutable err_1) = remap::compute(original, g.bytes())
        if err_1 != nil {
            g.fail("formatted generated Go source code could not be mapped back to the original code:", err_1.error())
        }
        for anno_1 in g.annotations {
            let (new_1, ok) = m.find(((*anno_1.begin) as integer), ((*anno_1.end) as integer))
            if not ok {
                g.fail("span in formatted generated Go source code could not be mapped back to the original code")
            }
            *anno_1.begin = (new_1.pos as int32)
            *anno_1.end = (new_1.end as int32)
        }
    }
}

// Generate the header, including package definition
function (g: &Generator).generate_header() {
    g.p("// Code generated by protoc-gen-go. DO NOT EDIT.")
    if g.file.get_options().get_deprecated() {
        g.p("// ", g.file.name, " is a deprecated file.")
    } else {
        g.p("// source: ", g.file.name)
    }
    g.p()
    g.print_comments(strconv::itoa(PACKAGE_PATH))
    g.p()
    g.p("package ", g.file.package_name)
    g.p()
}

// deprecationComment is the standard comment added to deprecated
// messages, fields, enums, and enum values.
let deprecation_comment = "// Deprecated: Do not use."

// PrintComments prints any comments from the source .proto file.
// The path is a comma-separated list of integers.
// It returns an indication of whether any comments were printed.
// See descriptor.proto for its format.
export function (g: &Generator).print_comments(path_1: string) -> boolean {
    if not g.write_output {
        return false
    }
    {
        let (c, ok) = g.make_comments(path_1)
        if ok {
            g.p(c)
            return true
        }
    }
    return false
}

// makeComments generates the comment string for the field, no "\n" at the end
function (g: &Generator).make_comments(path_1: string) -> (string, boolean) {
    let (loc, ok) = g.file.comments[path_1]
    if not ok {
        return ("", false)
    }
    let w = &bytes::Buffer {}
    let mutable nl = ""
    for line in strings::split(strings::trim_suffix(loc.get_leading_comments(), "\n"), "\n") {
        fmt::fprintf(w, "%s//%s", nl, line)
        nl = "\n"
    }
    return (w.string(), true)
}

function (g: &Generator).file_by_name(filename: string) -> &FileDescriptor {
    return g.all_files_by_name[filename]
}

// weak returns whether the ith import of the current file is a weak import.
function (g: &Generator).weak(i: int32) -> boolean {
    for j in g.file.weak_dependency {
        if j == i {
            return true
        }
    }
    return false
}

// Generate the imports
function (g: &Generator).generate_imports_1() {
    let mutable imports = ({GoImportPath: GoPackageName})::new()
    for (i, s) in g.file.dependency {
        let fd = g.file_by_name(s)
        let import_path = fd.import_path
        if import_path == g.file.import_path {
            continue
        }
        if g.weak((i as int32)) {
            continue
        }
        {
            let (_, ok) = imports[import_path]
            if ok {
                continue
            }
        }
        let mutable package_name = g.go_package_name(import_path)
        {
            let (_, ok_1) = g.used_packages[import_path]
            if not ok_1 {
                package_name = "_"
            }
        }
        imports[import_path] = package_name
    }
    for import_path_1 in g.added_imports.keys() {
        imports[import_path_1] = g.go_package_name(import_path_1)
    }
    g.p("import (")
    g.p(g.pkg["fmt"] + " \"fmt\"")
    g.p(g.pkg["math"] + " \"math\"")
    g.p(g.pkg["proto"] + " ", (g.import_prefix as GoImportPath) + "github.com/golang/protobuf/proto")
    for (import_path_2, package_name_1) in imports {
        g.p(package_name_1, " ", (g.import_prefix as GoImportPath) + import_path_2)
    }
    g.p(")")
    g.p()
    for p in plugins {
        p.generate_imports(g.file)
        g.p()
    }
    g.p("// Reference imports to suppress errors if they are not otherwise used.")
    g.p("var _ = ", g.pkg["proto"], ".Marshal")
    g.p("var _ = ", g.pkg["fmt"], ".Errorf")
    g.p("var _ = ", g.pkg["math"], ".Inf")
    g.p()
}

function (mutable g: &Generator).generate_imported(id: &ImportedDescriptor) {
    let df = id.o.file()
    let filename = *df.name
    if df.import_path == g.file.import_path {
        return
    }
    if not support_type_aliases {
        g.fail(fmt::sprintf("%s: public imports require at least go1.9", filename))
    }
    g.used_packages[df.import_path] = true
    for sym in df.exported[id.o] {
        sym.generate_alias(g, filename, g.go_package_name(df.import_path))
    }
    g.p()
}

// Generate the enum definitions for this EnumDescriptor.
function (g: &Generator).generate_enum(enum: &EnumDescriptor) {
    let type_name = enum.type_name()
    let cc_type_name = camel_case_slice(type_name)
    let cc_prefix = enum.prefix()
    let mutable deprecated_enum = ""
    if enum.get_options().get_deprecated() {
        deprecated_enum = deprecation_comment
    }
    g.print_comments(enum.path)
    g.p("type ", annotate(enum.file_field, enum.path, cc_type_name), " int32", deprecated_enum)
    g.file.add_export(enum, EnumSymbol { name: cc_type_name, proto3: enum.proto3() })
    g.p("const (")
    for (i, e) in enum.value {
        let etor_path = fmt::sprintf("%s,%d,%d", enum.path, ENUM_VALUE_PATH, i)
        g.print_comments(etor_path)
        let mutable deprecated_value = ""
        if e.get_options().get_deprecated() {
            deprecated_value = deprecation_comment
        }
        let name = cc_prefix + *e.name
        g.p(annotate(enum.file_field, etor_path, name), " ", cc_type_name, " = ", e.number, " ", deprecated_value)
        g.file.add_export(enum, ConstOrVarSymbol { sym: name, typ: "const", cast: cc_type_name })
    }
    g.p(")")
    g.p()
    g.p("var ", cc_type_name, "_name = map[int32]string{")
    let mutable generated = ({int32: boolean})::new()
    for e_1 in enum.value {
        let mutable duplicate = ""
        {
            let (_, present) = generated[*e_1.number]
            if present {
                duplicate = "// Duplicate value: "
            }
        }
        g.p(duplicate, e_1.number, ": ", strconv::quote(*e_1.name), ",")
        generated[*e_1.number] = true
    }
    g.p("}")
    g.p()
    g.p("var ", cc_type_name, "_value = map[string]int32{")
    for e_2 in enum.value {
        g.p(strconv::quote(*e_2.name), ": ", e_2.number, ",")
    }
    g.p("}")
    g.p()
    if not enum.proto3() {
        g.p("func (x ", cc_type_name, ") Enum() *", cc_type_name, " {")
        g.p("p := new(", cc_type_name, ")")
        g.p("*p = x")
        g.p("return p")
        g.p("}")
        g.p()
    }
    g.p("func (x ", cc_type_name, ") String() string {")
    g.p("return ", g.pkg["proto"], ".EnumName(", cc_type_name, "_name, int32(x))")
    g.p("}")
    g.p()
    if not enum.proto3() {
        g.p("func (x *", cc_type_name, ") UnmarshalJSON(data []byte) error {")
        g.p("value, err := ", g.pkg["proto"], ".UnmarshalJSONEnum(", cc_type_name, "_value, data, \"", cc_type_name, "\")")
        g.p("if err != nil {")
        g.p("return err")
        g.p("}")
        g.p("*x = ", cc_type_name, "(value)")
        g.p("return nil")
        g.p("}")
        g.p()
    }
    let mutable indexes: [string] = nil
    {
        let mutable m = enum.parent
        while m != nil {
            indexes = ([string]) { strconv::itoa(m.index) }.extend(indexes)
            m = m.parent
        }
    }
    indexes = indexes.appending(strconv::itoa(enum.index))
    g.p("func (", cc_type_name, ") EnumDescriptor() ([]byte, []int) {")
    g.p("return ", g.file.var_name(), ", []int{", strings::join(indexes, ", "), "}")
    g.p("}")
    g.p()
    if (enum.file_field.get_package() == "google.protobuf") and (enum.get_name() == "NullValue") {
        g.p("func (", cc_type_name, ") XXX_WellKnownType() string { return \"", enum.get_name(), "\" }")
        g.p()
    }
    g.generate_enum_registration(enum)
}

// The tag is a string like "varint,2,opt,name=fieldname,def=7" that
// identifies details of the field for the protocol buffer marshaling and unmarshaling
// code.  The fields are:
//
//	wire encoding
//	protocol tag number
//	opt,req,rep for optional, required, or repeated
//	packed whether the encoding is "packed" (optional; repeated primitives only)
//	name= the original declared name
//	enum= the name of the enum type if it is an enum-typed field.
//	proto3 if this field is in a proto3 message
//	def= string representation of the default value, if any.
//
// The default value must be in a representation that can be used at run-time
// to generate the default value. Thus bools become 0 and 1, for instance.
function (g: &Generator).go_tag(message: &Descriptor, field: &descriptor::FieldDescriptorProto, wiretype: string) -> string {
    let mutable optrepreq = ""
    when {
        is_optional(field) => {
            optrepreq = "opt"
        }
        is_required(field) => {
            optrepreq = "req"
        }
        is_repeated(field) => {
            optrepreq = "rep"
        }
    }
    let mutable default_value: string = ""
    {
        let dv = field.default_value
        if dv != nil {
            default_value = *dv
            when *field.type is {
                descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_BOOL => {
                    if default_value == "true" {
                        default_value = "1"
                    } else {
                        default_value = "0"
                    }
                }
                descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_STRING | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_BYTES => {
                }
                descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_ENUM => {
                    let mutable obj = g.object_named(field.get_type_name())
                    {
                        let (id, ok) = try_as<&ImportedDescriptor>(obj)
                        if ok {
                            obj = id.o
                        }
                    }
                    let (mutable enum, ok_1) = try_as<&EnumDescriptor>(obj)
                    if not ok_1 {
                        log::printf("obj is a %T", obj)
                        {
                            let (id_1, ok_2) = try_as<&ImportedDescriptor>(obj)
                            if ok_2 {
                                log::printf("id.o is a %T", id_1.o)
                            }
                        }
                        g.fail("unknown enum type", camel_case_slice(obj.type_name()))
                    }
                    default_value = enum.integer_value_as_string(default_value)
                }
                descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_FLOAT => {
                    {
                        let def = default_value
                        if (def != "inf") and (def != "-inf") and (def != "nan") {
                            {
                                let (f, err) = strconv::parse_float(default_value, 32)
                                if err == nil {
                                    default_value = fmt::sprint((f as float32))
                                }
                            }
                        }
                    }
                }
                descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_DOUBLE => {
                    {
                        let def_1 = default_value
                        if (def_1 != "inf") and (def_1 != "-inf") and (def_1 != "nan") {
                            {
                                let (f_1, err_1) = strconv::parse_float(default_value, 64)
                                if err_1 == nil {
                                    default_value = fmt::sprint(f_1)
                                }
                            }
                        }
                    }
                }
            }
            default_value = ",def=" + default_value
        }
    }
    let mutable enum_1 = ""
    if *field.type == descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_ENUM {
        let mutable obj_1 = g.object_named(field.get_type_name())
        {
            let (id_2, ok_3) = try_as<&ImportedDescriptor>(obj_1)
            if ok_3 {
                obj_1 = id_2.o
            }
        }
        enum_1 = ",enum="
        {
            let pkg = obj_1.file().get_package()
            if pkg != "" {
                enum_1 += pkg + "."
            }
        }
        enum_1 += camel_case_slice(obj_1.type_name())
    }
    let mutable packed = ""
    if ((field.options != nil) and field.options.get_packed()) or (message.proto3() and ((field.options == nil) or (field.options.packed == nil)) and is_repeated(field) and is_scalar(field)) {
        packed = ",packed"
    }
    let field_name = field.get_name()
    let mutable name = field_name
    if *field.type == descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_GROUP {
        name = *field.type_name
        {
            let i = strings::last_index(name, ".")
            if i >= 0 {
                name = name[i + 1..]
            }
        }
    }
    {
        let json = field.get_json_name()
        if (field.extendee == nil) and (json != "") and (json != name) {
            name += ",json=" + json
        }
    }
    name = ",name=" + name
    if message.proto3() {
        name += ",proto3"
    }
    let mutable oneof = ""
    if field.oneof_index != nil {
        oneof = ",oneof"
    }
    return strconv::quote(fmt::sprintf("%s,%d,%s%s%s%s%s%s", wiretype, field.get_number(), optrepreq, packed, name, enum_1, oneof, default_value))
}

function needs_star(typ: descriptor::FieldDescriptorProto_Type) -> boolean {
    when typ is {
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_GROUP => {
            return false
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_MESSAGE => {
            return false
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_BYTES => {
            return false
        }
    }
    return true
}

// TypeName is the printed name appropriate for an item. If the object is in the current file,
// TypeName drops the package name and underscores the rest.
// Otherwise the object is from another package; and the result is the underscored
// package name followed by the item name.
// The result always has an initial capital.
export function (g: &Generator).type_name(obj: Object) -> string {
    return g.default_package_name(obj) + camel_case_slice(obj.type_name())
}

// GoType returns a string representing the type name, and the wire type
export function (g: &Generator).go_type(message: &Descriptor, field: &descriptor::FieldDescriptorProto) -> (string, string) {
    let mutable typ: string = ""
    _ = typ
    let mutable wire: string = ""
    _ = wire
    when *field.type is {
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_DOUBLE => {
            (typ, wire) = ("float64", "fixed64")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_FLOAT => {
            (typ, wire) = ("float32", "fixed32")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_INT64 => {
            (typ, wire) = ("int64", "varint")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_UINT64 => {
            (typ, wire) = ("uint64", "varint")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_INT32 => {
            (typ, wire) = ("int32", "varint")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_UINT32 => {
            (typ, wire) = ("uint32", "varint")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_FIXED64 => {
            (typ, wire) = ("uint64", "fixed64")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_FIXED32 => {
            (typ, wire) = ("uint32", "fixed32")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_BOOL => {
            (typ, wire) = ("bool", "varint")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_STRING => {
            (typ, wire) = ("string", "bytes")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_GROUP => {
            let desc = g.object_named(field.get_type_name())
            (typ, wire) = ("*" + g.type_name(desc), "group")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_MESSAGE => {
            let desc_1 = g.object_named(field.get_type_name())
            (typ, wire) = ("*" + g.type_name(desc_1), "bytes")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_BYTES => {
            (typ, wire) = ("[]byte", "bytes")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_ENUM => {
            let desc_2 = g.object_named(field.get_type_name())
            (typ, wire) = (g.type_name(desc_2), "varint")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_SFIXED32 => {
            (typ, wire) = ("int32", "fixed32")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_SFIXED64 => {
            (typ, wire) = ("int64", "fixed64")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_SINT32 => {
            (typ, wire) = ("int32", "zigzag32")
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_SINT64 => {
            (typ, wire) = ("int64", "zigzag64")
        }
        _ => {
            g.fail("unknown type for", field.get_name())
        }
    }
    if is_repeated(field) {
        typ = "[]" + typ
    } else if (message != nil) and message.proto3() {
        return (typ, wire)
    } else if (field.oneof_index != nil) and (message != nil) {
        return (typ, wire)
    } else if needs_star(*field.type) {
        typ = "*" + typ
    }
    return (typ, wire)
}

export function (mutable g: &Generator).record_type_use(t: string) {
    {
        let (_, ok) = g.type_name_to_object[t]
        if not ok {
            return
        }
    }
    let import_path = g.object_named(t).go_import_path()
    if import_path == g.output_import_path {
        return
    }
    g.add_import(import_path)
    g.used_packages[import_path] = true
}

// Method names that may be generated.  Fields with these names get an
// underscore appended. Any change to this set is a potential incompatible
// API change because it changes generated field names.
let method_names = ([string; 8]) { "Reset", "String", "ProtoMessage", "Marshal", "Unmarshal", "ExtensionRangeArray", "ExtensionMap", "Descriptor" }

// Names of messages in the `google.protobuf` package for which
// we will generate XXX_WellKnownType methods.
let well_known_types = ({string: boolean}) { "Any": true, "Duration": true, "Empty": true, "Struct": true, "Timestamp": true, "Value": true, "ListValue": true, "DoubleValue": true, "FloatValue": true, "Int64Value": true, "UInt64Value": true, "Int32Value": true, "UInt32Value": true, "BoolValue": true, "StringValue": true, "BytesValue": true }

// getterDefault finds the default value for the field to return from a getter,
// regardless of if it's a built in default or explicit from the source. Returns e.g. "nil", `""`, "Default_MessageType_FieldName"
function (g: &Generator).getter_default(field: &descriptor::FieldDescriptorProto, go_message_type: string) -> string {
    if is_repeated(field) {
        return "nil"
    }
    {
        let def = field.get_default_value()
        if def != "" {
            let default_constant = g.default_constant_name(go_message_type, field.get_name())
            if *field.type != descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_BYTES {
                return default_constant
            }
            return "append([]byte(nil), " + default_constant + "...)"
        }
    }
    when *field.type is {
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_BOOL => {
            return "false"
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_STRING => {
            return "\"\""
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_GROUP | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_MESSAGE | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_BYTES => {
            return "nil"
        }
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_ENUM => {
            let obj = g.object_named(field.get_type_name())
            let mutable enum: &EnumDescriptor = nil
            {
                let (id, ok) = try_as<&ImportedDescriptor>(obj)
                if ok {
                    (enum, _) = assert_as<&EnumDescriptor>(id.o)
                } else {
                    (enum, _) = assert_as<&EnumDescriptor>(obj)
                }
            }
            if enum == nil {
                log::printf("don't know how to generate getter for %s", field.get_name())
                return "nil"
            }
            if enum.value.length() == 0 {
                return "0 // empty enum"
            }
            let first = enum.value[0].get_name()
            return g.default_package_name(obj) + enum.prefix() + first
        }
        _ => {
            return "0"
        }
    }
}

// defaultConstantName builds the name of the default constant from the message
// type name and the untouched field name, e.g. "Default_MessageType_FieldName"
function (g: &Generator).default_constant_name(go_message_type: string, proto_field_name: string) -> string {
    return "Default_" + go_message_type + "_" + camel_case(proto_field_name)
}

// msgCtx contains the context for the generator functions.
struct MsgCtx {
    go_name: string,
    message: &Descriptor,
}

// fieldCommon contains data common to all types of fields.
struct FieldCommon {
    go_name: string,
    proto_name: string,
    getter_name: string,
    go_type: string,
    tags: string,
    full_path: string,
}

// getProtoName gets the proto name of a field, e.g. "field_name" or "descriptor".
function (f: &FieldCommon).get_proto_name() -> string {
    return f.proto_name
}

// getGoType returns the go type of the field  as a string, e.g. "*int32".
function (f: &FieldCommon).get_go_type() -> string {
    return f.go_type
}

// simpleField is not weak, not a oneof, not an extension. Can be required, optional or repeated.
struct SimpleField {
    private FieldCommon,
    proto_type_name: string,
    proto_type: descriptor::FieldDescriptorProto_Type,
    deprecated: string,
    getter_def: string,
    proto_def: string,
    comment: string,
}

// decl prints the declaration of the field in the struct (if any).
function (f: &SimpleField).decl(g: &Generator, mc: &MsgCtx) {
    g.p(f.comment, annotate(mc.message.file_field, f.full_path, f.go_name), "\t", f.go_type, "\t`", f.tags, "`", f.deprecated)
}

// getter prints the getter for the field.
function (f: &SimpleField).getter(g: &Generator, mc: &MsgCtx) {
    let mutable star = ""
    let mutable tname = f.go_type
    if needs_star(f.proto_type) and (tname[0] == '*') {
        tname = tname[1..]
        star = "*"
    }
    if f.deprecated != "" {
        g.p(f.deprecated)
    }
    g.p("func (m *", mc.go_name, ") ", annotate(mc.message.file_field, f.full_path, f.getter_name), "() " + tname + " {")
    if f.getter_def == "nil" {
        g.p("if m != nil {")
        g.p("return m." + f.go_name)
        g.p("}")
        g.p("return nil")
        g.p("}")
        g.p()
        return
    }
    if mc.message.proto3() {
        g.p("if m != nil {")
    } else {
        g.p("if m != nil && m." + f.go_name + " != nil {")
    }
    g.p("return " + star + "m." + f.go_name)
    g.p("}")
    g.p("return ", f.getter_def)
    g.p("}")
    g.p()
}

// setter prints the setter method of the field.
function (f: &SimpleField).setter(g: &Generator, mc: &MsgCtx) {
}

// getProtoDef returns the default value explicitly stated in the proto file, e.g "yoshi" or "5".
function (f: &SimpleField).get_proto_def() -> string {
    return f.proto_def
}

// getProtoTypeName returns the protobuf type name for the field as returned by field.GetTypeName(), e.g. ".google.protobuf.Duration".
function (f: &SimpleField).get_proto_type_name() -> string {
    return f.proto_type_name
}

// getProtoType returns the *field.Type value, e.g. descriptor.FieldDescriptorProto_TYPE_FIXED64.
function (f: &SimpleField).get_proto_type() -> descriptor::FieldDescriptorProto_Type {
    return f.proto_type
}

// oneofSubFields are kept slize held by each oneofField. They do not appear in the top level slize of fields for the message.
struct OneofSubField {
    private FieldCommon,
    proto_type_name: string,
    proto_type: descriptor::FieldDescriptorProto_Type,
    oneof_type_name: string,
    field_number: integer,
    getter_def: string,
    proto_def: string,
    deprecated: string,
}

// typedNil prints a nil casted to the pointer to this field.
// - for XXX_OneofWrappers
function (f: &OneofSubField).typed_nil(g: &Generator) {
    g.p("(*", f.oneof_type_name, ")(nil),")
}

// getProtoDef returns the default value explicitly stated in the proto file, e.g "yoshi" or "5".
function (f: &OneofSubField).get_proto_def() -> string {
    return f.proto_def
}

// getProtoTypeName returns the protobuf type name for the field as returned by field.GetTypeName(), e.g. ".google.protobuf.Duration".
function (f: &OneofSubField).get_proto_type_name() -> string {
    return f.proto_type_name
}

// getProtoType returns the *field.Type value, e.g. descriptor.FieldDescriptorProto_TYPE_FIXED64.
function (f: &OneofSubField).get_proto_type() -> descriptor::FieldDescriptorProto_Type {
    return f.proto_type
}

// oneofField represents the oneof on top level.
// The alternative fields within the oneof are represented by oneofSubField.
struct OneofField {
    private FieldCommon,
    sub_fields: [&OneofSubField],
    comment: string,
}

// decl prints the declaration of the field in the struct (if any).
function (f: &OneofField).decl(g: &Generator, mc: &MsgCtx) {
    let mutable comment = f.comment
    for sf in f.sub_fields {
        comment += "//\t*" + sf.oneof_type_name + "\n"
    }
    g.p(comment, annotate(mc.message.file_field, f.full_path, f.go_name), " ", f.go_type, " `", f.tags, "`")
}

// getter for a oneof field will print additional discriminators and interfaces for the oneof,
// also it prints all the getters for the sub fields.
function (f: &OneofField).getter(g: &Generator, mc: &MsgCtx) {
    g.p("type ", f.go_type, " interface {")
    g.p(f.go_type, "()")
    g.p("}")
    g.p()
    for sf in f.sub_fields {
        g.p("type ", annotate(mc.message.file_field, sf.full_path, sf.oneof_type_name), " struct {")
        g.p(annotate(mc.message.file_field, sf.full_path, sf.go_name), " ", sf.go_type, " `", sf.tags, "`")
        g.p("}")
        g.p()
    }
    for sf_1 in f.sub_fields {
        g.p("func (*", sf_1.oneof_type_name, ") ", f.go_type, "() {}")
        g.p()
    }
    g.p("func (m *", mc.go_name, ") ", annotate(mc.message.file_field, f.full_path, f.getter_name), "() ", f.go_type, " {")
    g.p("if m != nil { return m.", f.go_name, " }")
    g.p("return nil")
    g.p("}")
    g.p()
    for sf_2 in f.sub_fields {
        if sf_2.deprecated != "" {
            g.p(sf_2.deprecated)
        }
        g.p("func (m *", mc.go_name, ") ", annotate(mc.message.file_field, sf_2.full_path, sf_2.getter_name), "() " + sf_2.go_type + " {")
        g.p("if x, ok := m.", f.getter_name, "().(*", sf_2.oneof_type_name, "); ok {")
        g.p("return x.", sf_2.go_name)
        g.p("}")
        g.p("return ", sf_2.getter_def)
        g.p("}")
        g.p()
    }
}

// setter prints the setter method of the field.
function (f: &OneofField).setter(g: &Generator, mc: &MsgCtx) {
}

// topLevelField interface implemented by all types of fields on the top level (not oneofSubField).
interface TopLevelField {
    private function decl(g: &Generator, mc: &MsgCtx)
    private function getter(g: &Generator, mc: &MsgCtx)
    private function setter(g: &Generator, mc: &MsgCtx)
}

// defField interface implemented by all types of fields that can have defaults (not oneofField, but instead oneofSubField).
interface DefField {
    private function get_proto_def() -> string
    private function get_proto_name() -> string
    private function get_go_type() -> string
    private function get_proto_type_name() -> string
    private function get_proto_type() -> descriptor::FieldDescriptorProto_Type
}

// generateDefaultConstants adds constants for default values if needed, which is only if the default value is.
// explicit in the proto.
function (g: &Generator).generate_default_constants(mc: &MsgCtx, top_level_fields: [TopLevelField]) {
    let mutable d_fields = ([DefField])::with_length(0)
    for pf in top_level_fields {
        {
            let (f, ok) = try_as<&OneofField>(pf)
            if ok {
                for osf in f.sub_fields {
                    d_fields = d_fields.appending(osf)
                }
                continue
            }
        }
        d_fields = d_fields.appending(assert_as<DefField>(pf))
    }
    for df in d_fields {
        let mutable def = df.get_proto_def()
        if def == "" {
            continue
        }
        let fieldname = g.default_constant_name(mc.go_name, df.get_proto_name())
        let mutable typename = df.get_go_type()
        if typename[0] == '*' {
            typename = typename[1..]
        }
        let mutable kind = "const "
        when {
            (typename == "bool") => {
            }
            (typename == "string") => {
                def = strconv::quote(def)
            }
            (typename == "[]byte") => {
                def = "[]byte(" + strconv::quote(unescape(def)) + ")"
                kind = "var "
            }
            (def == "inf") | (def == "-inf") | (def == "nan") => {
                when def is {
                    "inf" => {
                        def = "math.Inf(1)"
                    }
                    "-inf" => {
                        def = "math.Inf(-1)"
                    }
                    "nan" => {
                        def = "math.NaN()"
                    }
                }
                if df.get_proto_type() == descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_FLOAT {
                    def = "float32(" + def + ")"
                }
                kind = "var "
            }
            (df.get_proto_type() == descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_FLOAT) => {
                {
                    let (f_1, err) = strconv::parse_float(def, 32)
                    if err == nil {
                        def = fmt::sprint((f_1 as float32))
                    }
                }
            }
            (df.get_proto_type() == descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_DOUBLE) => {
                {
                    let (f_2, err_1) = strconv::parse_float(def, 64)
                    if err_1 == nil {
                        def = fmt::sprint(f_2)
                    }
                }
            }
            (df.get_proto_type() == descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_ENUM) => {
                let obj = g.object_named(df.get_proto_type_name())
                let mutable enum: &EnumDescriptor = nil
                {
                    let (id, ok_1) = try_as<&ImportedDescriptor>(obj)
                    if ok_1 {
                        (enum, _) = assert_as<&EnumDescriptor>(id.o)
                    } else {
                        (enum, _) = assert_as<&EnumDescriptor>(obj)
                    }
                }
                if enum == nil {
                    log::printf("don't know how to generate constant for %s", fieldname)
                    continue
                }
                def = g.default_package_name(obj) + enum.prefix() + def
            }
        }
        g.p(kind, fieldname, " ", typename, " = ", def)
        g.file.add_export(mc.message, ConstOrVarSymbol { sym: fieldname, typ: kind, cast: "" })
    }
    g.p()
}

// generateInternalStructFields just adds the XXX_<something> fields to the message struct.
function (g: &Generator).generate_internal_struct_fields(mc: &MsgCtx, top_level_fields: [TopLevelField]) {
    g.p("XXX_NoUnkeyedLiteral\tstruct{} `json:\"-\"`")
    if mc.message.extension_range.length() > 0 {
        let mutable messageset = ""
        {
            let opts = mc.message.options
            if (opts != nil) and opts.get_message_set_wire_format() {
                messageset = "protobuf_messageset:\"1\" "
            }
        }
        g.p(g.pkg["proto"], ".XXX_InternalExtensions `", messageset, "json:\"-\"`")
    }
    g.p("XXX_unrecognized\t[]byte `json:\"-\"`")
    g.p("XXX_sizecache\tint32 `json:\"-\"`")
}

// generateOneofFuncs adds all the utility functions for oneof, including marshalling, unmarshalling and sizer.
function (g: &Generator).generate_oneof_funcs(mc: &MsgCtx, top_level_fields: [TopLevelField]) {
    let mutable ofields = ([&OneofField])::with_length(0)
    for f in top_level_fields {
        {
            let (o, ok) = try_as<&OneofField>(f)
            if ok {
                ofields = ofields.appending(o)
            }
        }
    }
    if ofields.length() == 0 {
        return
    }
    g.p("// XXX_OneofWrappers is for the internal use of the proto package.")
    g.p("func (*", mc.go_name, ") XXX_OneofWrappers() []interface{} {")
    g.p("return []interface{}{")
    for of in ofields {
        for sf in of.sub_fields {
            sf.typed_nil(g)
        }
    }
    g.p("}")
    g.p("}")
    g.p()
}

// generateMessageStruct adds the actual struct with it's members (but not methods) to the output.
function (g: &Generator).generate_message_struct(mc: &MsgCtx, top_level_fields: [TopLevelField]) {
    let comments = g.print_comments(mc.message.path)
    if mc.message.get_options().get_deprecated() {
        if comments {
            g.p("//")
        }
        g.p(deprecation_comment)
    }
    g.p("type ", annotate(mc.message.file_field, mc.message.path, mc.go_name), " struct {")
    for pf in top_level_fields {
        pf.decl(g, mc)
    }
    g.generate_internal_struct_fields(mc, top_level_fields)
    g.p("}")
}

// generateGetters adds getters for all fields, including oneofs and weak fields when applicable.
function (g: &Generator).generate_getters(mc: &MsgCtx, top_level_fields: [TopLevelField]) {
    for pf in top_level_fields {
        pf.getter(g, mc)
    }
}

// generateSetters add setters for all fields, including oneofs and weak fields when applicable.
function (g: &Generator).generate_setters(mc: &MsgCtx, top_level_fields: [TopLevelField]) {
    for pf in top_level_fields {
        pf.setter(g, mc)
    }
}

// generateCommonMethods adds methods to the message that are not on a per field basis.
function (g: &Generator).generate_common_methods(mc: &MsgCtx) {
    g.p("func (m *", mc.go_name, ") Reset() { *m = ", mc.go_name, "{} }")
    g.p("func (m *", mc.go_name, ") String() string { return ", g.pkg["proto"], ".CompactTextString(m) }")
    g.p("func (*", mc.go_name, ") ProtoMessage() {}")
    let mutable indexes: [string] = nil
    {
        let mutable m = mc.message
        while m != nil {
            indexes = ([string]) { strconv::itoa(m.index) }.extend(indexes)
            m = m.parent
        }
    }
    g.p("func (*", mc.go_name, ") Descriptor() ([]byte, []int) {")
    g.p("return ", g.file.var_name(), ", []int{", strings::join(indexes, ", "), "}")
    g.p("}")
    g.p()
    if (mc.message.file_field.get_package() == "google.protobuf") and well_known_types[mc.message.get_name()] {
        g.p("func (*", mc.go_name, ") XXX_WellKnownType() string { return \"", mc.message.get_name(), "\" }")
        g.p()
    }
    if mc.message.extension_range.length() > 0 {
        g.p()
        g.p("var extRange_", mc.go_name, " = []", g.pkg["proto"], ".ExtensionRange{")
        for r in mc.message.extension_range {
            let end = fmt::sprint(*r.end - 1)
            g.p("{Start: ", r.start, ", End: ", end, "},")
        }
        g.p("}")
        g.p("func (*", mc.go_name, ") ExtensionRangeArray() []", g.pkg["proto"], ".ExtensionRange {")
        g.p("return extRange_", mc.go_name)
        g.p("}")
        g.p()
    }
    g.p("func (m *", mc.go_name, ") XXX_Unmarshal(b []byte) error {")
    g.p("return xxx_messageInfo_", mc.go_name, ".Unmarshal(m, b)")
    g.p("}")
    g.p("func (m *", mc.go_name, ") XXX_Marshal(b []byte, deterministic bool) ([]byte, error) {")
    g.p("return xxx_messageInfo_", mc.go_name, ".Marshal(b, m, deterministic)")
    g.p("}")
    g.p("func (m *", mc.go_name, ") XXX_Merge(src ", g.pkg["proto"], ".Message) {")
    g.p("xxx_messageInfo_", mc.go_name, ".Merge(m, src)")
    g.p("}")
    g.p("func (m *", mc.go_name, ") XXX_Size() int {")
    g.p("return xxx_messageInfo_", mc.go_name, ".Size(m)")
    g.p("}")
    g.p("func (m *", mc.go_name, ") XXX_DiscardUnknown() {")
    g.p("xxx_messageInfo_", mc.go_name, ".DiscardUnknown(m)")
    g.p("}")
    g.p("var xxx_messageInfo_", mc.go_name, " ", g.pkg["proto"], ".InternalMessageInfo")
    g.p()
}

// Generate the type, methods and default constant definitions for this Descriptor.
function (g: &Generator).generate_message(message: &Descriptor) {
    let mutable top_level_fields = ([TopLevelField])::with_length(0)
    let mutable o_fields = ({int32: &OneofField})::new()
    let type_name = message.type_name()
    let go_type_name = camel_case_slice(type_name)
    let mutable used_names = ({string: boolean})::new()
    for n in method_names {
        used_names[n] = true
    }
    let alloc_names = function(mutable ns: [string]...) -> [string] {
        label 'loop_:
        loop {
            for n_1 in ns {
                if used_names[n_1] {
                    for i in 0..<ns.length() {
                        ns[i] += "_"
                    }
                    continue 'loop_
                }
            }
            for n_2 in ns {
                used_names[n_2] = true
            }
            return ns
        }
    }
    let mutable map_field_types = ({&descriptor::FieldDescriptorProto: string})::new()
    for (i_1, field) in message.field {
        let base = camel_case(*field.name)
        let mutable ns_1 = alloc_names(base, "Get" + base)
        let (field_name, field_getter_name) = (ns_1[0], ns_1[1])
        let (mutable typename, wiretype) = g.go_type(message, field)
        let json_name = *field.name
        let mutable tag = fmt::sprintf("protobuf:%s json:%q", g.go_tag(message, field, wiretype), json_name + ",omitempty")
        let oneof = field.oneof_index != nil
        if oneof and (o_fields[*field.oneof_index] == nil) {
            let odp = message.oneof_decl[((*field.oneof_index) as integer)]
            let base_1 = camel_case(odp.get_name())
            let names = alloc_names(base_1, "Get" + base_1)
            let (fname, gname) = (names[0], names[1])
            let oneof_full_path = fmt::sprintf("%s,%d,%d", message.path, MESSAGE_ONEOF_PATH, *field.oneof_index)
            let (mutable c, mutable ok) = g.make_comments(oneof_full_path)
            if ok {
                c += "\n//\n"
            }
            c += "// Types that are valid to be assigned to " + fname + ":\n"
            let dname = "is" + go_type_name + "_" + fname
            let mutable tag_1 = "protobuf_oneof:\"" + odp.get_name() + "\""
            let of = OneofField { FieldCommon: FieldCommon { go_name: fname, getter_name: gname, go_type: dname, tags: tag_1, proto_name: odp.get_name(), full_path: oneof_full_path }, comment: c }
            top_level_fields = top_level_fields.appending(&of)
            o_fields[*field.oneof_index] = &of
        }
        if *field.type == descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_MESSAGE {
            let desc = g.object_named(field.get_type_name())
            {
                let (d, mutable ok_1) = try_as<&Descriptor>(desc)
                if ok_1 and d.get_options().get_map_entry() {
                    let (key_field, val_field) = (d.field[0], d.field[1])
                    let (mutable key_type, key_wire) = g.go_type(d, key_field)
                    let (mutable val_type, val_wire) = g.go_type(d, val_field)
                    let (key_tag, val_tag) = (g.go_tag(d, key_field, key_wire), g.go_tag(d, val_field, val_wire))
                    key_type = strings::trim_prefix(key_type, "*")
                    when *val_field.type is {
                        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_ENUM => {
                            val_type = strings::trim_prefix(val_type, "*")
                            g.record_type_use(val_field.get_type_name())
                        }
                        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_MESSAGE => {
                            g.record_type_use(val_field.get_type_name())
                        }
                        _ => {
                            val_type = strings::trim_prefix(val_type, "*")
                        }
                    }
                    typename = fmt::sprintf("map[%s]%s", key_type, val_type)
                    map_field_types[field] = typename
                    tag += fmt::sprintf(" protobuf_key:%s protobuf_val:%s", key_tag, val_tag)
                }
            }
        }
        let mutable field_deprecated = ""
        if field.get_options().get_deprecated() {
            field_deprecated = deprecation_comment
        }
        let dvalue = g.getter_default(field, go_type_name)
        if oneof {
            let mutable tname = go_type_name + "_" + field_name
            loop {
                let mutable ok_2 = true
                for desc_1 in message.nested {
                    if camel_case_slice(desc_1.type_name()) == tname {
                        ok_2 = false
                        break
                    }
                }
                for enum in message.enums {
                    if camel_case_slice(enum.type_name()) == tname {
                        ok_2 = false
                        break
                    }
                }
                if not ok_2 {
                    tname += "_"
                    continue
                }
                break
            }
            let mutable oneof_field = o_fields[*field.oneof_index]
            let mutable tag_2 = "protobuf:" + g.go_tag(message, field, wiretype)
            let sf = OneofSubField { FieldCommon: FieldCommon { go_name: field_name, getter_name: field_getter_name, go_type: typename, tags: tag_2, proto_name: field.get_name(), full_path: fmt::sprintf("%s,%d,%d", message.path, MESSAGE_FIELD_PATH, i_1) }, proto_type_name: field.get_type_name(), field_number: ((*field.number) as integer), proto_type: *field.type, getter_def: dvalue, proto_def: field.get_default_value(), oneof_type_name: tname, deprecated: field_deprecated }
            oneof_field.sub_fields = oneof_field.sub_fields.appending(&sf)
            g.record_type_use(field.get_type_name())
            continue
        }
        let field_full_path = fmt::sprintf("%s,%d,%d", message.path, MESSAGE_FIELD_PATH, i_1)
        let (mutable c_1, mutable ok_3) = g.make_comments(field_full_path)
        if ok_3 {
            c_1 += "\n"
        }
        let rf = SimpleField { FieldCommon: FieldCommon { go_name: field_name, getter_name: field_getter_name, go_type: typename, tags: tag, proto_name: field.get_name(), full_path: field_full_path }, proto_type_name: field.get_type_name(), proto_type: *field.type, deprecated: field_deprecated, getter_def: dvalue, proto_def: field.get_default_value(), comment: c_1 }
        let pf: TopLevelField = &rf
        top_level_fields = top_level_fields.appending(pf)
        g.record_type_use(field.get_type_name())
    }
    let mc = &MsgCtx { go_name: go_type_name, message: message }
    g.generate_message_struct(mc, top_level_fields)
    g.p()
    g.generate_common_methods(mc)
    g.p()
    g.generate_default_constants(mc, top_level_fields)
    g.p()
    g.generate_getters(mc, top_level_fields)
    g.p()
    g.generate_setters(mc, top_level_fields)
    g.p()
    g.generate_oneof_funcs(mc, top_level_fields)
    g.p()
    let mutable oneof_types: [string] = nil
    for f in top_level_fields {
        {
            let (of_1, mutable ok_4) = try_as<&OneofField>(f)
            if ok_4 {
                for osf in of_1.sub_fields {
                    oneof_types = oneof_types.appending(osf.oneof_type_name)
                }
            }
        }
    }
    let opts = message.options
    let ms = &MessageSymbol { sym: go_type_name, has_extensions: message.extension_range.length() > 0, is_message_set: (opts != nil) and opts.get_message_set_wire_format(), oneof_types: oneof_types }
    g.file.add_export(message, ms)
    for ext in message.ext {
        g.generate_extension(ext)
    }
    let mutable full_name = strings::join(message.type_name(), ".")
    if g.file.package != nil {
        full_name = *g.file.package + "." + full_name
    }
    g.add_initf("%s.RegisterType((*%s)(nil), %q)", g.pkg["proto"], go_type_name, full_name)
    for k in map_field_keys(map_field_types) {
        let mutable full_name_1 = strings::trim_prefix(*k.type_name, ".")
        g.add_initf("%s.RegisterMapType((%s)(nil), %q)", g.pkg["proto"], map_field_types[k], full_name_1)
    }
}

type ByTypeName = [&descriptor::FieldDescriptorProto]

export function (a: ByTypeName).len() -> integer {
    return a.length()
}

export function (mutable a: ByTypeName).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: ByTypeName).less(i: integer, j: integer) -> boolean {
    return *a[i].type_name < *a[j].type_name
}

// mapFieldKeys returns the keys of m in a consistent order.
function map_field_keys(m: {&descriptor::FieldDescriptorProto: string}) -> [&descriptor::FieldDescriptorProto] {
    let mutable keys = ([&descriptor::FieldDescriptorProto])::with_capacity(m.length())
    for k in m.keys() {
        keys = keys.appending(k)
    }
    sort::sort((keys as ByTypeName))
    return keys
}

let escape_chars = ([byte; 256]) { 'a': '\a', 'b': '\b', 'f': '\f', 'n': '\n', 'r': '\r', 't': '\t', 'v': '\v', '\\': '\\', '"': '"', '\'': '\'', '?': '?' }

// unescape reverses the "C" escaping that protoc does for default values of bytes fields.
// It is best effort in that it effectively ignores malformed input. Seemingly invalid escape
// sequences are conveyed, unmodified, into the decoded result.
function unescape(mutable s: string) -> string {
    let mutable out: [byte] = nil
    while s.length() > 0 {
        if (s[0] != '\\') or (s.length() < 2) {
            out = out.appending(s[0])
            s = s[1..]
        } else {
            {
                let c = escape_chars[s[1]]
                if c != 0 {
                    out = out.appending(c)
                    s = s[2..]
                } else if (s[1] == 'x') or (s[1] == 'X') {
                    if s.length() < 4 {
                        out = out.extend(s[..<2])
                        s = s[2..]
                        continue
                    }
                    let (v, err) = strconv::parse_uint(s[2..<4], 16, 8)
                    if err != nil {
                        out = out.extend(s[..<4])
                    } else {
                        out = out.appending((v as byte))
                    }
                    s = s[4..]
                } else if ('0' <= s[1]) and (s[1] <= '7') {
                    let mutable n = s[1..].length() - strings::trim_left(s[1..], "01234567").length()
                    if n > 3 {
                        n = 3
                    }
                    let (v_1, err_1) = strconv::parse_uint(s[1..<1 + n], 8, 8)
                    if err_1 != nil {
                        out = out.extend(s[..<1 + n])
                    } else {
                        out = out.appending((v_1 as byte))
                    }
                    s = s[1 + n..]
                } else {
                    out = out.appending(s[0])
                    s = s[1..]
                }
            }
        }
    }
    return (out as string)
}

function (g: &Generator).generate_extension(ext: &ExtensionDescriptor) {
    let cc_type_name = ext.desc_name()
    let ext_obj = g.object_named(*ext.extendee)
    let mutable ext_desc: &Descriptor = nil
    {
        let (id, ok) = try_as<&ImportedDescriptor>(ext_obj)
        if ok {
            ext_desc = assert_as<&Descriptor>(id.o)
        } else {
            ext_desc = assert_as<&Descriptor>(ext_obj)
        }
    }
    let extended_type = "*" + g.type_name(ext_obj)
    let field = ext.FieldDescriptorProto
    let (field_type, wire_type) = g.go_type(ext.parent, field)
    let tag = g.go_tag(ext_desc, field, wire_type)
    g.record_type_use(*ext.extendee)
    {
        let n = ext.FieldDescriptorProto.type_name
        if n != nil {
            g.record_type_use(*n)
        }
    }
    let mutable type_name = ext.type_name()
    if ext_desc.get_options().get_message_set_wire_format() and (type_name[type_name.length() - 1] == "message_set_extension") {
        type_name = type_name[..<type_name.length() - 1]
    }
    let mutable ext_name = strings::join(type_name, ".")
    if g.file.package != nil {
        ext_name = *g.file.package + "." + ext_name
    }
    g.p("var ", cc_type_name, " = &", g.pkg["proto"], ".ExtensionDesc{")
    g.p("ExtendedType: (", extended_type, ")(nil),")
    g.p("ExtensionType: (", field_type, ")(nil),")
    g.p("Field: ", field.number, ",")
    g.p("Name: \"", ext_name, "\",")
    g.p("Tag: ", tag, ",")
    g.p("Filename: \"", g.file.get_name(), "\",")
    g.p("}")
    g.p()
    g.add_initf("%s.RegisterExtension(%s)", g.pkg["proto"], ext.desc_name())
    g.file.add_export(ext, ConstOrVarSymbol { sym: cc_type_name, typ: "var", cast: "" })
}

function (mutable g: &Generator).generate_init_function() {
    if g.init.length() == 0 {
        return
    }
    g.p("func init() {")
    for l in g.init {
        g.p(l)
    }
    g.p("}")
    g.init = nil
}

function (g: &Generator).generate_file_descriptor(file: &FileDescriptor) {
    let mutable pb = assert_as<&descriptor::FileDescriptorProto>(proto::clone(file.FileDescriptorProto))
    pb.source_code_info = nil
    let (mutable b, err) = proto::marshal(pb)
    if err != nil {
        g.fail(err.error())
    }
    let buf: bytes::Buffer = bytes::Buffer {}
    let (w, _) = gzip::new_writer_level(&buf, gzip::BEST_COMPRESSION)
    w.write(b)
    w.close()
    b = buf.bytes()
    let v = file.var_name()
    g.p()
    g.p("func init() { ", g.pkg["proto"], ".RegisterFile(", strconv::quote(*file.name), ", ", v, ") }")
    g.p("var ", v, " = []byte{")
    g.p("// ", b.length(), " bytes of a gzipped FileDescriptorProto")
    while b.length() > 0 {
        let mutable n = 16
        if n > b.length() {
            n = b.length()
        }
        let mutable s = ""
        for c in b[..<n] {
            s += fmt::sprintf("0x%02x,", c)
        }
        g.p(s)
        b = b[n..]
    }
    g.p("}")
}

function (g: &Generator).generate_enum_registration(enum: &EnumDescriptor) {
    let mutable pkg = enum.file().get_package()
    if pkg != "" {
        pkg += "."
    }
    let type_name = enum.type_name()
    let cc_type_name = camel_case_slice(type_name)
    g.add_initf("%s.RegisterEnum(%q, %[3]s_name, %[3]s_value)", g.pkg["proto"], pkg + cc_type_name, cc_type_name)
}

// Is c an ASCII lower-case letter?
function is_ascii_lower(c: byte) -> boolean {
    return ('a' <= c) and (c <= 'z')
}

// Is c an ASCII digit?
function is_ascii_digit(c: byte) -> boolean {
    return ('0' <= c) and (c <= '9')
}

// CamelCase returns the CamelCased name.
// If there is an interior underscore followed by a lower case letter,
// drop the underscore and convert the letter to upper case.
// There is a remote possibility of this rewrite causing a name collision,
// but it's so remote we're prepared to pretend it's nonexistent - since the
// C++ generator lowercases names, it's extremely unlikely to have two fields
// with different capitalizations.
// In short, _my_field_name_2 becomes XMyFieldName_2.
export function camel_case(s: string) -> string {
    if s == "" {
        return ""
    }
    let mutable t = ([byte])::with_capacity(32)
    let mutable i = 0
    if s[0] == '_' {
        t = t.appending('X')
        i += 1
    }
    while i < s.length() {
        let mutable c = s[i]
        if (c == '_') and ((i + 1) < s.length()) and is_ascii_lower(s[i + 1]) {
            i += 1
            continue
        }
        if is_ascii_digit(c) {
            t = t.appending(c)
            i += 1
            continue
        }
        if is_ascii_lower(c) {
            c ^= ' '
        }
        t = t.appending(c)
        while ((i + 1) < s.length()) and is_ascii_lower(s[i + 1]) {
            i += 1
            t = t.appending(s[i])
        }
        i += 1
    }
    return (t as string)
}

// CamelCaseSlice is like CamelCase, but the argument is a slice of strings to
// be joined with "_".
export function camel_case_slice(elem: [string]) -> string {
    return camel_case(strings::join(elem, "_"))
}

// dottedSlice turns a sliced name into a dotted name.
function dotted_slice(elem: [string]) -> string {
    return strings::join(elem, ".")
}

// Is this field optional?
function is_optional(field: &descriptor::FieldDescriptorProto) -> boolean {
    return (field.label != nil) and (*field.label == descriptor::FIELD_DESCRIPTOR_PROTO_LABEL_OPTIONAL)
}

// Is this field required?
function is_required(field: &descriptor::FieldDescriptorProto) -> boolean {
    return (field.label != nil) and (*field.label == descriptor::FIELD_DESCRIPTOR_PROTO_LABEL_REQUIRED)
}

// Is this field repeated?
function is_repeated(field: &descriptor::FieldDescriptorProto) -> boolean {
    return (field.label != nil) and (*field.label == descriptor::FIELD_DESCRIPTOR_PROTO_LABEL_REPEATED)
}

// Is this field a scalar numeric type?
function is_scalar(field: &descriptor::FieldDescriptorProto) -> boolean {
    if field.type == nil {
        return false
    }
    when *field.type is {
        descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_DOUBLE | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_FLOAT | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_INT64 | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_UINT64 | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_INT32 | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_FIXED64 | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_FIXED32 | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_BOOL | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_UINT32 | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_ENUM | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_SFIXED32 | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_SFIXED64 | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_SINT32 | descriptor::FIELD_DESCRIPTOR_PROTO_TYPE_SINT64 => {
            return true
        }
        _ => {
            return false
        }
    }
}

// badToUnderscore is the mapping function used to generate Go names from package names,
// which can be dotted in the input .proto file.  It replaces non-identifier characters such as
// dot or dash with underscore.
function bad_to_underscore(r: character) -> character {
    if unicode::is_letter(r) or unicode::is_digit(r) or (r == '_') {
        return r
    }
    return '_'
}

// baseName returns the last path element of the name, with the last dotted suffix removed.
function base_name(mutable name: string) -> string {
    {
        let i = strings::last_index(name, "/")
        if i >= 0 {
            name = name[i + 1..]
        }
    }
    {
        let i_1 = strings::last_index(name, ".")
        if i_1 >= 0 {
            name = name[0..<i_1]
        }
    }
    return name
}

// The SourceCodeInfo message describes the location of elements of a parsed
// .proto file by way of a "path", which is a sequence of integers that
// describe the route from a FileDescriptorProto to the relevant submessage.
// The path alternates between a field number of a repeated field, and an index
// into that repeated field. The constants below define the field numbers that
// are used.
//
// See descriptor.proto for more information about this.
// tag numbers in FileDescriptorProto
const PACKAGE_PATH = 2
const MESSAGE_PATH = 4
const ENUM_PATH = 5
// tag numbers in DescriptorProto
const MESSAGE_FIELD_PATH = 2
const MESSAGE_MESSAGE_PATH = 3
const MESSAGE_ENUM_PATH = 4
const MESSAGE_ONEOF_PATH = 8
// tag numbers in EnumDescriptorProto
const ENUM_VALUE_PATH = 2

let mutable support_type_aliases: boolean

function init() {
    for tag in build::default.release_tags {
        if tag == "go1.9" {
            support_type_aliases = true
            return
        }
    }
}
