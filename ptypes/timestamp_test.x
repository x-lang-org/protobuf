// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module ptypes

import math
import testing
import time
import "github.com/golang/protobuf/proto"
import "github.com/golang/protobuf/ptypes/timestamp" as tspb

let tests = ([struct { ts: &tspb::Timestamp, valid: boolean, t: time::Time }]) { struct { ts: &tspb::Timestamp, valid: boolean, t: time::Time } { ts: &tspb::Timestamp { seconds: 0, nanos: 0 }, valid: true, t: utc_date(1970, 1, 1) }, struct { ts: &tspb::Timestamp, valid: boolean, t: time::Time } { ts: &tspb::Timestamp { seconds: math::MIN_INT64, nanos: math::MIN_INT32 }, valid: false, t: time::unix(math::MIN_INT64, math::MIN_INT32).utc() }, struct { ts: &tspb::Timestamp, valid: boolean, t: time::Time } { ts: &tspb::Timestamp { seconds: math::MIN_INT64, nanos: 0 }, valid: false, t: time::unix(math::MIN_INT64, 0).utc() }, struct { ts: &tspb::Timestamp, valid: boolean, t: time::Time } { ts: &tspb::Timestamp { seconds: MIN_VALID_SECONDS, nanos: 0 }, valid: true, t: utc_date(1, 1, 1) }, struct { ts: &tspb::Timestamp, valid: boolean, t: time::Time } { ts: &tspb::Timestamp { seconds: math::MAX_INT64, nanos: math::MAX_INT32 }, valid: false, t: time::unix(math::MAX_INT64, math::MAX_INT32).utc() }, struct { ts: &tspb::Timestamp, valid: boolean, t: time::Time } { ts: &tspb::Timestamp { seconds: math::MAX_INT64, nanos: 1e9 - 1 }, valid: false, t: time::unix(math::MAX_INT64, 1e9 - 1).utc() }, struct { ts: &tspb::Timestamp, valid: boolean, t: time::Time } { ts: &tspb::Timestamp { seconds: MAX_VALID_SECONDS - 1, nanos: 1e9 - 1 }, valid: true, t: time::date(9999, 12, 31, 23, 59, 59, 1e9 - 1, time::utc) }, struct { ts: &tspb::Timestamp, valid: boolean, t: time::Time } { ts: &tspb::Timestamp { seconds: MAX_VALID_SECONDS, nanos: 0 }, valid: false, t: time::unix(MAX_VALID_SECONDS, 0).utc() }, struct { ts: &tspb::Timestamp, valid: boolean, t: time::Time } { ts: &tspb::Timestamp { seconds: -281836800, nanos: 0 }, valid: true, t: utc_date(1961, 1, 26) }, struct { ts: &tspb::Timestamp, valid: boolean, t: time::Time } { ts: &tspb::Timestamp { seconds: 1296000000, nanos: 0 }, valid: true, t: utc_date(2011, 1, 26) }, struct { ts: &tspb::Timestamp, valid: boolean, t: time::Time } { ts: &tspb::Timestamp { seconds: 1296012345, nanos: 940483 }, valid: true, t: time::date(2011, 1, 26, 3, 25, 45, 940483, time::utc) } }

export function test_validate_timestamp(t: &testing::T) {
    for s in tests {
        let got = validate_timestamp(s.ts)
        if (got == nil) != s.valid {
            t.errorf("validateTimestamp(%v) = %v, want %v", s.ts, got, s.valid)
        }
    }
}

export function test_timestamp(t: &testing::T) {
    for s in tests {
        let (got, err) = timestamp(s.ts)
        if (err == nil) != s.valid {
            t.errorf("Timestamp(%v) error = %v, but valid = %t", s.ts, err, s.valid)
        } else if s.valid and (got != s.t) {
            t.errorf("Timestamp(%v) = %v, want %v", s.ts, got, s.t)
        }
    }
    let (got_1, err_1) = timestamp(nil)
    let want = time::unix(0, 0).utc()
    if got_1 != want {
        t.errorf("Timestamp(nil) = %v, want %v", got_1, want)
    }
    if err_1 == nil {
        t.errorf("Timestamp(nil) error = nil, expected error")
    }
}

export function test_timestamp_proto(t: &testing::T) {
    for s in tests {
        let (got, err) = timestamp_proto(s.t)
        if (err == nil) != s.valid {
            t.errorf("TimestampProto(%v) error = %v, but valid = %t", s.t, err, s.valid)
        } else if s.valid and not proto::equal(got, s.ts) {
            t.errorf("TimestampProto(%v) = %v, want %v", s.t, got, s.ts)
        }
    }
}

export function test_timestamp_string(t: &testing::T) {
    for test in ([struct { ts: &tspb::Timestamp, want: string }]) { struct { ts: &tspb::Timestamp, want: string } { ts: &tspb::Timestamp { seconds: 0, nanos: 0 }, want: "1970-01-01T00:00:00Z" } } {
        let got = timestamp_string(test.ts)
        if got != test.want {
            t.errorf("TimestampString(%v) = %q, want %q", test.ts, got, test.want)
        }
    }
}

function utc_date(year: integer, month: integer, day: integer) -> time::Time {
    return time::date(year, (month as time::Month), day, 0, 0, 0, 0, time::utc)
}

export function test_timestamp_now(t: &testing::T) {
    let before = time::now()
    let ts = timestamp_now()
    let after = time::now()
    let (tm, err) = timestamp(ts)
    if err != nil {
        t.errorf("between %v and %v\nTimestampNow() = %v\nwhich is invalid (%v)", before, after, ts, err)
    }
    if tm.before(before) or tm.after(after) {
        t.errorf("between %v and %v\nTimestamp(TimestampNow()) = %v", before, after, tm)
    }
}
