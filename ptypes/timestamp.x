// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module ptypes

import errors
import fmt
import time
import "github.com/golang/protobuf/ptypes/timestamp" as timestamppb

// Range of google.protobuf.Duration as specified in timestamp.proto.
// Seconds field of the earliest valid Timestamp.
// This is time.Date(1, 1, 1, 0, 0, 0, 0, time.UTC).Unix().
const MIN_VALID_SECONDS = -62135596800
// Seconds field just after the latest valid Timestamp.
// This is time.Date(10000, 1, 1, 0, 0, 0, 0, time.UTC).Unix().
const MAX_VALID_SECONDS = 253402300800

// Timestamp converts a timestamppb.Timestamp to a time.Time.
// It returns an error if the argument is invalid.
//
// Unlike most Go functions, if Timestamp returns an error, the first return
// value is not the zero time.Time. Instead, it is the value obtained from the
// time.Unix function when passed the contents of the Timestamp, in the UTC
// locale. This may or may not be a meaningful time; many invalid Timestamps
// do map to valid time.Times.
//
// A nil Timestamp returns an error. The first return value in that case is
// undefined.
//
// Deprecated: Call the ts.AsTime and ts.CheckValid methods instead.
export function timestamp(ts: &timestamppb::Timestamp) -> (time::Time, Error) {
    let mutable t: time::Time = time::Time {}
    if ts == nil {
        t = time::unix(0, 0).utc()
    } else {
        t = time::unix(ts.seconds, (ts.nanos as int64)).utc()
    }
    return (t, validate_timestamp(ts))
}

// TimestampNow returns a google.protobuf.Timestamp for the current time.
//
// Deprecated: Call the timestamppb.Now function instead.
export function timestamp_now() -> &timestamppb::Timestamp {
    let (ts, err) = timestamp_proto(time::now())
    if err != nil {
        panic("ptypes: time.Now() out of Timestamp range")
    }
    return ts
}

// TimestampProto converts the time.Time to a google.protobuf.Timestamp proto.
// It returns an error if the resulting Timestamp is invalid.
//
// Deprecated: Call the timestamppb.New function instead.
export function timestamp_proto(t: time::Time) -> (&timestamppb::Timestamp, Error) {
    let ts = &timestamppb::Timestamp { seconds: t.unix(), nanos: (t.nanosecond() as int32) }
    {
        let err = validate_timestamp(ts)
        if err != nil {
            return (nil, err)
        }
    }
    return (ts, nil)
}

// TimestampString returns the RFC 3339 string for valid Timestamps.
// For invalid Timestamps, it returns an error message in parentheses.
//
// Deprecated: Call the ts.AsTime method instead,
// followed by a call to the Format method on the time.Time value.
export function timestamp_string(ts: &timestamppb::Timestamp) -> string {
    let (t, err) = timestamp(ts)
    if err != nil {
        return fmt::sprintf("(%v)", err)
    }
    return t.format(time::RFC3339_NANO)
}

// validateTimestamp determines whether a Timestamp is valid.
// A valid timestamp represents a time in the range [0001-01-01, 10000-01-01)
// and has a Nanos field in the range [0, 1e9).
//
// If the Timestamp is valid, validateTimestamp returns nil.
// Otherwise, it returns an error that describes the problem.
//
// Every valid Timestamp can be represented by a time.Time,
// but the converse is not true.
function validate_timestamp(ts: &timestamppb::Timestamp) -> Error {
    if ts == nil {
        return errors::new("timestamp: nil Timestamp")
    }
    if ts.seconds < MIN_VALID_SECONDS {
        return fmt::errorf("timestamp: %v before 0001-01-01", ts)
    }
    if ts.seconds >= MAX_VALID_SECONDS {
        return fmt::errorf("timestamp: %v after 10000-01-01", ts)
    }
    if (ts.nanos < 0) or (ts.nanos >= 1e9) {
        return fmt::errorf("timestamp: %v: nanos not in range [0, 1e9)", ts)
    }
    return nil
}
