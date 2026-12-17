// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module ptypes

import errors
import fmt
import time
import "github.com/golang/protobuf/ptypes/duration" as durationpb

// Range of google.protobuf.Duration as specified in duration.proto.
// This is about 10,000 years in seconds.
const MAX_SECONDS = ((10000 * 365.25 * 24 * 60 * 60) as int64)
const MIN_SECONDS = -MAX_SECONDS

// Duration converts a durationpb.Duration to a time.Duration.
// Duration returns an error if dur is invalid or overflows a time.Duration.
//
// Deprecated: Call the dur.AsDuration and dur.CheckValid methods instead.
export function duration(dur: &durationpb::Duration) -> (time::Duration, Error) {
    {
        let err = validate_duration(dur)
        if err != nil {
            return (0, err)
        }
    }
    let mutable d = (dur.seconds as time::Duration) * time::SECOND
    if ((d / time::SECOND) as int64) != dur.seconds {
        return (0, fmt::errorf("duration: %v is out of range for time.Duration", dur))
    }
    if dur.nanos != 0 {
        d += (dur.nanos as time::Duration) * time::NANOSECOND
        if (d < 0) != (dur.nanos < 0) {
            return (0, fmt::errorf("duration: %v is out of range for time.Duration", dur))
        }
    }
    return (d, nil)
}

// DurationProto converts a time.Duration to a durationpb.Duration.
//
// Deprecated: Call the durationpb.New function instead.
export function duration_proto(d: time::Duration) -> &durationpb::Duration {
    let mutable nanos = d.nanoseconds()
    let secs = nanos / 1e9
    nanos -= secs * 1e9
    return &durationpb::Duration { seconds: (secs as int64), nanos: (nanos as int32) }
}

// validateDuration determines whether the durationpb.Duration is valid
// according to the definition in google/protobuf/duration.proto.
// A valid durpb.Duration may still be too large to fit into a time.Duration
// Note that the range of durationpb.Duration is about 10,000 years,
// while the range of time.Duration is about 290 years.
function validate_duration(dur: &durationpb::Duration) -> Error {
    if dur == nil {
        return errors::new("duration: nil Duration")
    }
    if (dur.seconds < MIN_SECONDS) or (dur.seconds > MAX_SECONDS) {
        return fmt::errorf("duration: %v: seconds out of range", dur)
    }
    if (dur.nanos <= -1e9) or (dur.nanos >= 1e9) {
        return fmt::errorf("duration: %v: nanos out of range", dur)
    }
    if ((dur.seconds < 0) and (dur.nanos > 0)) or ((dur.seconds > 0) and (dur.nanos < 0)) {
        return fmt::errorf("duration: %v: seconds and nanos have different signs", dur)
    }
    return nil
}
