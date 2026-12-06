#!/usr/bin/env bash
# Run the tests: test/run.sh [cli] [install] [tmux]   (default: all three)
cd "$(dirname "$0")" || exit 2
rc=0
for t in "${@:-cli install tmux}"; do
    for name in $t; do bash "./$name.sh" || rc=1; done
done
[ $rc -eq 0 ] && echo "# all passed" || echo "# FAILED"
exit $rc
