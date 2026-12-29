#!/bin/bash
# Runs the job a file names, for .github/workflows/msi-job.yml. Run from the repository root:
#   realm/dev/msi_job.sh msi-job.txt OUT_DIR
# The file: one line "<script> [argument ...]" (a committed .sh or .py under tools/ or realm/dev/), and optionally a line
# "timeout=<minutes>" (default 60, most 350). Blank lines and lines starting with # are skipped. The line is split into
# words and passed on as it is; no shell reads it, so no pipes, quotes or variables.
# The script gets HH_JOB_OUT, the folder whose files are sent back. OUT_DIR gets status.txt, log.txt and out/.
# Exit: the script's own, 124 after the time limit, 2 for a job file that is refused.
set -u
[ $# = 2 ] || { echo "usage: msi_job.sh JOB_FILE OUT_DIR" >&2; exit 2; }
job_file=$1
mkdir -p "$2/out" || exit 2
result=$(cd "$2" && pwd)
start=$SECONDS
command_line=""
finish() { # exit_code word
	{
		echo "$2 exit=$1 seconds=$((SECONDS - start))"
		echo "commit=$(git rev-parse HEAD 2>/dev/null)"
		echo "host=$(hostname) cores=$(nproc)"
		echo "job=$command_line"
	} >"$result/status.txt"
	echo "MSI_JOB $(head -1 "$result/status.txt")"
	exit "$1"
}
refuse() { echo "MSI_JOB refused: $*" | tee "$result/log.txt" >&2; finish 2 refused; }

[ -f "$job_file" ] && [ ! -L "$job_file" ] || refuse "no $job_file at the branch root"
minutes=60
words=()
lines=0
while IFS= read -r line || [ -n "$line" ]; do
	line=${line%$'\r'}
	case "$line" in
	'' | '#'*) ;;
	timeout=*) minutes=${line#timeout=} ;;
	*) lines=$((lines + 1)); command_line=$line; read -r -a words <<<"$line" ;;
	esac
done <"$job_file"
[ "$lines" = 1 ] || refuse "$job_file needs exactly one script line, found $lines"
[[ "$minutes" =~ ^[1-9][0-9]{0,2}$ ]] && [ "$minutes" -le 350 ] || refuse "timeout must be 1 to 350 minutes"
script=${words[0]}
[[ "$script" =~ ^(tools|realm/dev)/[A-Za-z0-9_./-]+\.(sh|py)$ ]] && [[ "$script" != *..* ]] ||
	refuse "the script must be a .sh or .py under tools/ or realm/dev/: $script"
git ls-files --error-unmatch -- "$script" >/dev/null 2>&1 || refuse "not a committed file: $script"
[ ! -L "$script" ] && case "$(realpath -- "$script")" in "$(pwd -P)/tools/"* | "$(pwd -P)/realm/dev/"*) true ;; *) false ;; esac ||
	refuse "the script is a link or leads elsewhere: $script"

case "$script" in *.py) run=(python3 "$script") ;; *) run=(bash "$script") ;; esac
echo "MSI_JOB start: $command_line (at most $minutes min)"
# A cancelled run must still leave a status for the publish step.
trap 'finish 130 cancelled' INT TERM
HH_JOB_OUT="$result/out" timeout --kill-after=60 "${minutes}m" "${run[@]}" "${words[@]:1}" 2>&1 | tee "$result/log.txt"
rc=${PIPESTATUS[0]}
case "$rc" in 0) finish 0 ok ;; 124) finish 124 timeout ;; *) finish "$rc" failed ;; esac
