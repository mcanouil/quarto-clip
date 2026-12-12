#!/usr/bin/env bash
#
# Clip - Website render check
# Checks that a website render copies each clip, cover image and track,
# and that each page names them from its own folder.
# Writes TAP to standard output.
#
# @license MIT
# @copyright 2026 Mickaël Canouil
# @author Mickaël Canouil

set -euo pipefail

if [[ $# -ne 1 ]]; then
	echo "Usage: check.sh <path of index.html in the output folder>" >&2
	exit 2
fi

site="$(dirname "$1")"
count=0
failed=0

report() {
	count=$((count + 1))
	if [[ "$1" == "ok" ]]; then
		echo "ok ${count} - $2"
	else
		echo "not ok ${count} - $2"
		failed=1
	fi
}

for file in media/ok.mp4 media/ok.png media/ok.vtt media/ok.fr.vtt guide/local.mp4 guide/local.png; do
	if [[ -f "${site}/${file}" ]]; then
		report ok "${file} is in the output folder"
	else
		report fail "${file} is in the output folder"
	fi
done

page="${site}/guide/page.html"
for pattern in \
	'<source src="../media/ok.mp4" type="video/mp4">' \
	'poster="../media/ok.png"' \
	'<track kind="captions" src="../media/ok.vtt"' \
	'aria-label="A blue square that stays still for one second."' \
	'<source src="local.mp4#t=0.5" type="video/mp4">' \
	'data-clip-start="0.5"'; do
	if grep -qF -- "${pattern}" "${page}"; then
		report ok "guide/page.html has ${pattern}"
	else
		report fail "guide/page.html has ${pattern}"
	fi
done

echo "1..${count}"
exit "${failed}"
