#!/bin/sh
# Sends candidate title links to the YouTube and Netflix apps on a paired
# Apple TV, one at a time, so the form each app accepts can be found without
# installing a build. Watch the TV and note what each link opens.
#
# Usage: scripts/try-links.sh [device name or identifier]
#
# The device defaults to the Apple TV named "Gym". List devices with:
#   xcrun devicectl list devices
#
# What this can and cannot show: the link is handed straight to the app at
# launch. For the app's own scheme (youtube://, nflx://) that is what the app
# receives when Penciled In opens the link. For an https link the system
# decides which app opens it, so an https link that works here still has to
# be confirmed from Penciled In itself.
#
# Record the results in docs/API-NOTES.md and docs/SECURITY.md.

set -u

DEVICE="${1:-Gym}"

# The Matrix trailer and Breaking Bad, the titles the tests use.
VIDEO="vKQi3bBA1y8"
NETFLIX_TITLE="70143836"

try() {
    bundle="$1"
    url="$2"
    printf '\n%s\n' "$url"
    if xcrun devicectl device process launch --device "$DEVICE" \
        --terminate-existing --payload-url "$url" "$bundle" >/dev/null 2>/tmp/try-links.err
    then
        printf '  sent. What opened? [t]itle, [h]ome, [n]othing: '
        read -r answer
        case "$answer" in
            t*) result="opened the title" ;;
            h*) result="opened the app's home" ;;
            *) result="opened nothing" ;;
        esac
    else
        result="could not be sent: $(tail -n 1 /tmp/try-links.err)"
    fi
    RESULTS="${RESULTS}
${url}
    ${result}"
}

RESULTS=""

echo "YouTube: the trailer for The Matrix should start playing."
for url in \
    "https://www.youtube.com/watch?v=${VIDEO}" \
    "youtube://watch/${VIDEO}" \
    "youtube://watch?v=${VIDEO}" \
    "youtube://www.youtube.com/watch?v=${VIDEO}" \
    "https://youtu.be/${VIDEO}"
do
    try com.google.ios.youtube "$url"
done

echo
echo "Netflix: Breaking Bad's page should open."
for url in \
    "https://www.netflix.com/title/${NETFLIX_TITLE}" \
    "https://www.netflix.com/watch/${NETFLIX_TITLE}" \
    "nflx://www.netflix.com/title/${NETFLIX_TITLE}" \
    "nflx://www.netflix.com/watch/${NETFLIX_TITLE}" \
    "nflx://title/${NETFLIX_TITLE}"
do
    try com.netflix.Netflix "$url"
done

printf '\nResults:%s\n' "$RESULTS"
