// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package remap handles tracking the locations of Go tokens in a source text
// across a rewrite by the Go formatter.

module remap

import fmt
import x.scanner
import x.token

// A Location represents a span of byte offsets in the source text.
export struct Location {
    export pos: integer `json:"Pos"`,
    export end: integer `json:"End"`,
}

// A Map represents a mapping between token locations in an input source text
// and locations in the correspnding output text.
export type Map = {Location: Location}

// Find reports whether the specified span is recorded by m, and if so returns
// the new location it was mapped to. If the input span was not found, the
// returned location is the same as the input.
export function (m: Map).find(pos: integer, end: integer) -> (Location, boolean) {
    let key = Location { pos: pos, end: end }
    {
        let (loc, ok) = m[key]
        if ok {
            return (loc, true)
        }
    }
    return (key, false)
}

function (mutable m: Map).add(opos: integer, oend: integer, npos: integer, nend: integer) {
    m[Location { pos: opos, end: oend }] = Location { pos: npos, end: nend }
}

// Compute constructs a location mapping from input to output.  An error is
// reported if any of the tokens of output cannot be mapped.
export function compute(input: [byte], output: [byte]) -> (Map, Error) {
    let itok = tokenize(input)
    let otok = tokenize(output)
    if itok.length() != otok.length() {
        return (nil, fmt::errorf("wrong number of tokens, %d ≠ %d", itok.length(), otok.length()))
    }
    let m = make(Map)
    for (i, ti) in itok {
        let to = otok[i]
        if ti.Token != to.Token {
            return (nil, fmt::errorf("token %d type mismatch: %s ≠ %s", i + 1, ti, to))
        }
        m.add(ti.pos, ti.end, to.pos, to.end)
    }
    return (m, nil)
}

// tokinfo records the span and type of a source token.
struct Tokinfo {
    pos: integer,
    end: integer,
    export token::Token,
}

function tokenize(src: [byte]) -> [Tokinfo] {
    let fs = token::new_file_set()
    let s: scanner::Scanner = scanner::Scanner {}
    s.init(fs.add_file("src", fs.base(), src.length()), src, nil, scanner::SCAN_COMMENTS)
    let mutable info: [Tokinfo] = nil
    loop {
        let (pos, next, lit) = s.scan()
        when next is {
            token::SEMICOLON => {
                continue
            }
        }
        info = info.appending(Tokinfo { pos: ((pos - 1) as integer), end: (((pos + (lit.length() as token::Pos)) - 1) as integer), Token: next })
        if next == token::EOF {
            break
        }
    }
    return info
}
