#!/bin/sh
# Every test of this package, one after the other: compiled together they need more than 8 GB.   sh pkg/web/check.sh
cd "$(dirname "$0")/../.." || exit 1
export BLOOD_JOBS="${BLOOD_JOBS:-1}"
grep -hoE '^(test|prop) "[^"]*"' pkg/web/*_tests.blood | sed 's/^[a-z]* "//; s/"$//' | while read -r t; do echo "$t"; blood test pkg/web -k "$t" || exit 1; done
