// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module remap

import x.format
import testing

export function test_errors(t: &testing::T) {
    let tests = ([struct { in: string, out: string }]) { struct { in: string, out: string } { in: "", out: "x" }, struct { in: string, out: string } { in: "x", out: "" }, struct { in: string, out: string } { in: "var x int = 5\n", out: "var x = 5\n" }, struct { in: string, out: string } { in: "these are \"one\" thing", out: "those are 'another' thing" } }
    for test in tests {
        let (m, err) = compute((test.in as [byte]), (test.out as [byte]))
        if err != nil {
            t.logf("Got expected error: %v", err)
            continue
        }
        t.errorf("Compute(%q, %q): got %+v, wanted error", test.in, test.out, m)
    }
}

export function test_matching(t: &testing::T) {
    const INPUT = "package foo\nvar s int\nfunc main(){}\n"
    let (output, mutable err) = format::source((INPUT as [byte]))
    if err != nil {
        t.fatalf("Formatting failed: %v", err)
    }
    let (m, _tmp) = compute((INPUT as [byte]), output)
    err = _tmp
    if err != nil {
        t.fatalf("Unexpected error: %v", err)
    }
    for (key, val) in m {
        let want = INPUT[key.pos..<key.end]
        let got = (output[val.pos..<val.end] as string)
        if got != want {
            t.errorf("Token at %d:%d: got %q, want %q", key.pos, key.end, got, want)
        }
    }
}
