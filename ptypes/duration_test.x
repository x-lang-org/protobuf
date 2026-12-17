// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module ptypes

import math
import testing
import time
import "github.com/golang/protobuf/proto"
import "github.com/golang/protobuf/ptypes/duration" as durpb

const MIN_GO_SECONDS = math::MIN_INT64 / (1e9 as int64)
const MAX_GO_SECONDS = math::MAX_INT64 / (1e9 as int64)

let duration_tests = ([struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration }]) { struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: 0, nanos: 0 }, is_valid: true, in_range: true, dur: 0 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: 100, nanos: 0 }, is_valid: true, in_range: true, dur: 100 * time::SECOND }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: -100, nanos: 0 }, is_valid: true, in_range: true, dur: -100 * time::SECOND }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: 100, nanos: 987 }, is_valid: true, in_range: true, dur: (100 * time::SECOND) + 987 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: -100, nanos: -987 }, is_valid: true, in_range: true, dur: -((100 * time::SECOND) + 987) }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: MAX_GO_SECONDS, nanos: ((math::MAX_INT64 - (1e9 * MAX_GO_SECONDS)) as int32) }, is_valid: true, in_range: true, dur: math::MAX_INT64 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: MIN_GO_SECONDS, nanos: ((math::MIN_INT64 - (1e9 * MIN_GO_SECONDS)) as int32) }, is_valid: true, in_range: true, dur: math::MIN_INT64 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: nil, is_valid: false, in_range: false, dur: 0 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: -100, nanos: 987 }, is_valid: false, in_range: false, dur: 0 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: 100, nanos: -987 }, is_valid: false, in_range: false, dur: 0 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: math::MIN_INT64, nanos: 0 }, is_valid: false, in_range: false, dur: 0 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: math::MAX_INT64, nanos: 0 }, is_valid: false, in_range: false, dur: 0 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: MAX_SECONDS, nanos: 1e9 - 1 }, is_valid: true, in_range: false, dur: 0 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: MIN_SECONDS, nanos: -(1e9 - 1) }, is_valid: true, in_range: false, dur: 0 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: MAX_SECONDS + 1, nanos: 0 }, is_valid: false, in_range: false, dur: 0 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: MIN_SECONDS - 1, nanos: -(1e9 - 1) }, is_valid: false, in_range: false, dur: 0 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: MAX_GO_SECONDS, nanos: ((math::MAX_INT64 - (1e9 * MAX_GO_SECONDS)) as int32) + 1 }, is_valid: true, in_range: false, dur: 0 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: MIN_GO_SECONDS, nanos: ((math::MIN_INT64 - (1e9 * MIN_GO_SECONDS)) as int32) - 1 }, is_valid: true, in_range: false, dur: 0 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: MAX_GO_SECONDS + 1, nanos: ((math::MAX_INT64 - (1e9 * MAX_GO_SECONDS)) as int32) }, is_valid: true, in_range: false, dur: 0 }, struct { proto: &durpb::Duration, is_valid: boolean, in_range: boolean, dur: time::Duration } { proto: &durpb::Duration { seconds: MIN_GO_SECONDS - 1, nanos: ((math::MIN_INT64 - (1e9 * MIN_GO_SECONDS)) as int32) }, is_valid: true, in_range: false, dur: 0 } }

export function test_validate_duration(t: &testing::T) {
    for test in duration_tests {
        let err = validate_duration(test.proto)
        let got_valid = (err == nil)
        if got_valid != test.is_valid {
            t.errorf("validateDuration(%v) = %t, want %t", test.proto, got_valid, test.is_valid)
        }
    }
}

export function test_duration(t: &testing::T) {
    for test in duration_tests {
        let (got, err) = duration(test.proto)
        let got_ok = (err == nil)
        let want_ok = test.is_valid and test.in_range
        if got_ok != want_ok {
            t.errorf("Duration(%v) ok = %t, want %t", test.proto, got_ok, want_ok)
        }
        if (err == nil) and (got != test.dur) {
            t.errorf("Duration(%v) = %v, want %v", test.proto, got, test.dur)
        }
    }
}

export function test_duration_proto(t: &testing::T) {
    for test in duration_tests {
        if test.is_valid and test.in_range {
            let got = duration_proto(test.dur)
            if not proto::equal(got, test.proto) {
                t.errorf("DurationProto(%v) = %v, want %v", test.dur, got, test.proto)
            }
        }
    }
}
