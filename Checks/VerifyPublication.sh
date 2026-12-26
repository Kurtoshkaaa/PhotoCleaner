#!/bin/sh
set -eu

# Keep simulator builds and local profiling available while the listing is in progress.
[ "${ACTION:-}" = install ] && [ "${CONFIGURATION:-}" = Release ] || exit 0
file="${1:?Missing path to Distribution.plist}"
status=0
report() {
    printf 'error: Distribution.plist — %s\n' "$1" >&2
    status=1
}
apple_id=$(/usr/bin/plutil -extract AppleID raw -o - "$file")
case "$apple_id" in
    ""|0*|*[!0-9]*) report "Set AppleID to the numeric App Store listing ID." ;;
esac
for key in TermsURL PrivacyURL; do
    value=$(/usr/bin/plutil -extract "$key" raw -o - "$file")
    host=$(printf '%s\n' "$value" | /usr/bin/awk -F/ '{print tolower($3)}')
    case "$value" in
        https://*.*) ;;
        *) report "Set $key to a published HTTPS page." ;;
    esac
    case "$host" in
        ""|*'@'*|*' '*|google.com|*.google.com|example.com|*.example.com) report "Replace the placeholder for $key." ;;
    esac
done
exit "$status"
