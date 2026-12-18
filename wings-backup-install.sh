#!/usr/bin/env bash
# =====================================================================
#  Wings Backup & Setup Tool - installer
#  Created & Developed by lord_diablo
#  Run as root:  sudo bash wings-backup-install.sh
#  Afterwards open the tool with:  wingsbackup
# =====================================================================
[ "$(id -u)" = 0 ] || { echo "Run as root: sudo bash wings-backup-install.sh"; exit 1; }
BRAND="Created & Developed by lord_diablo"

# ---------------- DIABLO ANIMATION LIBRARY (logo intro + live progress panel) ----------------
# Installed once, used by this installer and by the wingsbackup tool.
mkdir -p /usr/local/lib
cat > /usr/local/lib/diablo-loader.sh.new <<'EOF_LIB'
#!/usr/bin/env bash
# =====================================================================
#  DIABLO LOADER library - logo intro + live progress panel
#  Created & Developed by lord_diablo
#  Used by: wingsbackup (sourced). Demo: bash /usr/local/lib/diablo-loader.sh
# =====================================================================
BRAND="${BRAND:-Created & Developed by lord_diablo}"

# ---------------- helpers ----------------
# hb VAR BYTES -> "4.53 GB" / "12.00 MB" / "800.00 KB" / "12 B"
hb() {
  local b=${2:-0}
  if   ((b >= 1073741824)); then printf -v "$1" '%d.%02d GB' $((b / 1073741824)) $((b % 1073741824 * 100 / 1073741824))
  elif ((b >= 1048576));    then printf -v "$1" '%d.%02d MB' $((b / 1048576)) $((b % 1048576 * 100 / 1048576))
  elif ((b >= 1024));       then printf -v "$1" '%d.%02d KB' $((b / 1024)) $((b % 1024 * 100 / 1024))
  else printf -v "$1" '%d B' "$b"; fi
}
# ht VAR SECONDS -> "1h 02m 03s" / "04m 12s" / "12s" (negative = unknown)
ht() {
  local s=${2:-0}
  if   ((s < 0));     then printf -v "$1" 'calculating...'
  elif ((s >= 3600)); then printf -v "$1" '%dh %02dm %02ds' $((s / 3600)) $((s % 3600 / 60)) $((s % 60))
  elif ((s >= 60));   then printf -v "$1" '%02dm %02ds' $((s / 60)) $((s % 60))
  else printf -v "$1" '%ds' "$s"; fi
}
_now() { NOW=${EPOCHREALTIME/[.,]/}; }        # microseconds
# _probe MODE PID -> sets CUR (bytes done so far)
#   io = bytes the process has read | file:/p = size of a growing file
#   dir:/p = size of a growing folder | fd:N = read position of this shell's fd N
_probe() {
  local v=""
  case "$1" in
    io)     v="$(awk '/^rchar:/{print $2}' "/proc/$2/io" 2>/dev/null)" ;;
    file:*) v="$(stat -c%s "${1#file:}" 2>/dev/null)" ;;
    dir:*)  v="$(du -sb "${1#dir:}" 2>/dev/null | cut -f1)" ;;
    fd:*)   v="$(awk '/^pos:/{print $2}' "/proc/$$/fdinfo/${1#fd:}" 2>/dev/null)" ;;
  esac
  [[ "$v" =~ ^[0-9]+$ ]] && CUR=$v
  return 0
}

# ---------------- small spinner (fixed 3 seconds) ----------------
loading() {
  local msg="${1:-Loading}" i
  local -a sp=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
  local -a dots=("   " ".  " ".. " "...")
  if [[ ! -t 1 ]]; then echo "$msg ...  [$BRAND]"; return 0; fi
  printf '\033[?25l'
  for ((i = 0; i < 30; i++)); do
    printf '\r  \033[1;38;5;%sm%s\033[0m  %s%s \033[2m-  %s\033[0m ' $((196 + (i % 6) * 5)) "${sp[i % 10]}" "$msg" "${dots[i % 4]}" "$BRAND"
    sleep 0.1
  done
  printf '\r\033[K\033[?25h'; echo -e "  \033[32m✔\033[0m $msg - $BRAND"
}

type_line() {
  local c="$1" s="$2" i
  printf '  \033[1;38;5;%sm' "$c"
  for ((i = 0; i < ${#s}; i++)); do printf '%s' "${s:i:1}"; sleep 0.02; done
  printf '\033[0m\n'
}

logo_paint() {
  local up=$(( $3 - $1 ))
  printf '\033[%dA\r\033[1;38;5;%sm  %s\033[0m\033[K\033[%dB\r' "$up" "$2" "$4" "$up"
}

# ---------------- NEW ANIMATIONS (add-on: big check / cross, fire line, animated bars) ----------------
# Draws the 7 x 11 block grid held in _TICK_CELL (the cursor must be just below the grid)
_tick_draw() {
  local r c col line
  printf '\033[7A'
  for ((r = 0; r < 7; r++)); do
    line="  "
    for ((c = 0; c < 11; c++)); do
      col=${_TICK_CELL[r * 11 + c]:-0}
      if ((col)); then line+=$'\033[38;5;'"$col"$'m██'; else line+='  '; fi
    done
    printf '\r\033[K%s\033[0m\n' "$line"
  done
}
# _tick_recolor COLOR: gives every painted cell one colour
_tick_recolor() { local i; for i in "${!_TICK_CELL[@]}"; do ((_TICK_CELL[i])) && _TICK_CELL[i]=$1; done; }

# Light animations: set NO_ANIM=1 to switch every animation off (plain text only)
_anim_on() { [[ -t 1 && -z "${NO_ANIM:-}" ]]; }

# BIG check mark (light: ~9 redraws, about half a second)
big_tick() {
  local msg="${1:-Done}" i k f
  local -a pr=(3 4 5 6 5 4 3 2 1 0) pc=(0 1 2 3 4 5 6 7 8 9)
  local -a grad=(22 28 34 40 46 82 118 154 190 226) pulse=(118 46)
  [[ -t 1 ]] || return 0
  if [[ -n "${NO_ANIM:-}" ]]; then printf '  ✅ %s\n' "$msg"; return 0; fi
  _TICK_CELL=(); for ((i = 0; i < 77; i++)); do _TICK_CELL[i]=0; done
  printf '\033[?25l'
  for ((i = 0; i < 7; i++)); do echo; done
  for ((i = 0; i < 10; i++)); do
    k=$((pr[i] * 11 + pc[i])); _TICK_CELL[k]=${grad[i]}; _TICK_CELL[k + 1]=${grad[i]}
    if ((i % 2)); then _tick_draw; sleep 0.05; fi
  done
  _tick_recolor 231; _tick_draw; sleep 0.08
  for f in "${pulse[@]}"; do _tick_recolor "$f"; _tick_draw; sleep 0.06; done
  printf '  \033[1;32m%s\033[0m  \033[2m- %s\033[0m\n\n' "$msg" "$BRAND"
  printf '\033[?25h'
}
# BIG red cross for failures (light: ~6 redraws)
big_cross() {
  local msg="${1:-Failed}" i k f r
  local -a grad=(52 88 124 160 196 196 203) pulse=(203 196)
  [[ -t 1 ]] || return 0
  if [[ -n "${NO_ANIM:-}" ]]; then printf '  ❌ %s\n' "$msg"; return 0; fi
  _TICK_CELL=(); for ((i = 0; i < 77; i++)); do _TICK_CELL[i]=0; done
  printf '\033[?25l'
  for ((i = 0; i < 7; i++)); do echo; done
  for ((r = 0; r < 7; r++)); do
    k=$((r * 11 + 2 + r)); _TICK_CELL[k]=${grad[r]}; _TICK_CELL[k + 1]=${grad[r]}
    k=$((r * 11 + 8 - r)); _TICK_CELL[k]=${grad[r]}; _TICK_CELL[k + 1]=${grad[r]}
    if ((r % 2)); then _tick_draw; sleep 0.06; fi
  done
  _tick_recolor 231; _tick_draw; sleep 0.08
  for f in "${pulse[@]}"; do _tick_recolor "$f"; _tick_draw; sleep 0.06; done
  printf '  \033[1;31m%s\033[0m  \033[2m- %s\033[0m\n\n' "$msg" "$BRAND"
  printf '\033[?25h'
}
# NEW (one line, no sleep): step_bar CUR TOTAL "Label" -> [████░░░░] Step 2/3 - Label  (fire gradient)
step_bar() {
  local cur=$1 tot=$2 label="$3" i w=12 n s=""
  local -a g=(46 82 118 190 226 214 208 202 196 196 196 196)
  n=$((cur * w / tot))
  if ! _anim_on; then printf 'Step %s/%s - %s\n' "$cur" "$tot" "$label"; return 0; fi
  for ((i = 0; i < w; i++)); do
    if ((i < n)); then s+=$'\033[38;5;'"${g[i]}"$'m█'; else s+=$'\033[38;5;238m░'; fi
  done
  printf '  %s\033[0m \033[1mStep %s/%s\033[0m - %s\n' "$s" "$cur" "$tot" "$label"
}
# NEW (one line, ~0.3 s): a colour wave runs through the text once, then it stays bright
glow_line() {
  local t="$1" i j f len=${#1} s
  local -a g=(52 88 124 160 196 202 208 214 220 226 220 214 208 202 196)
  if ! _anim_on; then printf '  %s\n' "$t"; return 0; fi
  printf '\033[?25l'
  for ((f = 0; f < len + 4; f += 3)); do
    s=""
    for ((j = 0; j < len; j++)); do
      i=$((f - j)); ((i < 0 || i > 14)) && i=-1
      if ((i >= 0)); then s+=$'\033[1;38;5;'"${g[i]}"$'m'"${t:j:1}"; else s+=$'\033[1;38;5;231m'"${t:j:1}"; fi
    done
    printf '\r  %s\033[0m' "$s"; sleep 0.03
  done
  printf '\r  \033[1;38;5;231m%s\033[0m\n' "$t"; printf '\033[?25h'
}
# ui CMD ARGS...: runs the command only when a terminal is attached (keeps services / logs clean)
ui() { [[ -t 1 ]] && "$@"; return 0; }
# NEW (one line, ~0.2 s): short fade-in for a success message
flash_ok() {
  local m="$1" c
  if ! _anim_on; then printf '  ✅ %s\n' "$m"; return 0; fi
  for c in 22 28 34 40 46 82; do printf '\r  \033[1;38;5;%sm✅ %s\033[0m\033[K' "$c" "$m"; sleep 0.03; done
  printf '\n'
}
# NEW (about 0.7 s): confetti burst for a finished backup (only on a terminal)
confetti() {
  local f r c h s H=6 W=40
  local -a ch=(✦ '•' '*' ◆ +) cl=(46 226 208 196 51 201)
  _anim_on || return 0
  printf '\033[?25l'
  for ((r = 0; r < H; r++)); do echo; done
  for ((f = 0; f < 9; f++)); do
    printf '\033[%dA' "$H"
    for ((r = 0; r < H; r++)); do
      s="  "
      for ((c = 0; c < W; c++)); do
        h=$(( (c * 7 + r * 13 + f * 5) % 23 ))
        if ((h < 2 && r <= f)); then s+=$'\033[1;38;5;'"${cl[(c * 3 + r + f) % 6]}"'m'"${ch[(c + r + f) % 5]}"; else s+=' '; fi
      done
      printf '\r\033[K%s\033[0m\n' "$s"
    done
    sleep 0.07
  done
  printf '\033[%dA' "$H"
  for ((r = 0; r < H; r++)); do printf '\r\033[K\n'; done
  printf '\033[%dA\033[?25h' "$H"
}
# NEW (about 0.5 s): goodbye message that fades out when you leave the menu
goodbye() {
  local c
  if ! _anim_on; then echo "Goodbye!"; return 0; fi
  printf '\033[?25l'
  for c in 46 82 118 154 190 226 220 214 208 202; do printf '\r  \033[1;38;5;%sm👋 Goodbye! See you soon.\033[0m\033[K' "$c"; sleep 0.045; done
  printf '\n  \033[2m%s\033[0m\n\n\033[?25h' "$BRAND"
}
# fire coloured separator line (plain "=" without a terminal)
fire_line() {
  local i w=${1:-42} s=""
  local -a g=(52 88 124 160 196 202 208 214 220 226)
  if [[ ! -t 1 ]]; then printf '%*s\n' "$w" '' | tr ' ' '='; return 0; fi
  for ((i = 0; i < w; i++)); do s+=$'\033[1;38;5;'"${g[i * 10 / w]}"$'m═'; done
  printf '%s\033[0m\n' "$s"
}


# ---------------- BIG LOGO INTRO ----------------
big_loading() {
  local msg="${1:-Loading}" i r pass n w=50 pct t bar stage line H
  local -a art=(
'██████╗ ██╗ █████╗ ██████╗ ██╗      ██████╗ '
'██╔══██╗██║██╔══██╗██╔══██╗██║     ██╔═══██╗'
'██║  ██║██║███████║██████╔╝██║     ██║   ██║'
'██║  ██║██║██╔══██║██╔══██╗██║     ██║   ██║'
'██████╔╝██║██║  ██║██████╔╝███████╗╚██████╔╝'
'╚═════╝ ╚═╝╚═╝  ╚═╝╚═════╝ ╚══════╝ ╚═════╝ '
  )
  local -a fire=(220 214 208 202 196 160)
  local -a barcol=(160 196 202 208 214 220 226)
  local -a spins=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
  local -a stages=("Igniting the flames" "Checking system" "Checking Wings" "Preparing tools" "Almost ready")
  H=${#art[@]}
  printf -v line '%*s' 44 ''; line="${line// /═}"
  echo ""
  if [[ ! -t 1 ]]; then
    printf '  %s\n' "${art[@]}"; echo "  WINGS BACKUP & SETUP TOOL - $BRAND"; echo "  $msg ..."; return 0
  fi
  trap 'printf "\033[?25h\n"; exit 130' INT
  printf '\033[?25l'
  for ((r = 0; r < H; r++)); do printf '\033[38;5;52m  %s\033[0m\n' "${art[r]}"; sleep 0.12; done
  for ((r = H - 1; r >= 0; r--)); do logo_paint "$r" "${fire[r]}" "$H" "${art[r]}"; sleep 0.12; done
  for pass in 1 2; do
    for ((r = 0; r < H; r++)); do
      logo_paint "$r" 231 "$H" "${art[r]}"; sleep 0.05
      logo_paint "$r" "${fire[r]}" "$H" "${art[r]}"
    done
  done
  printf '\033[38;5;196m  %s\033[0m\n' "$line"
  type_line 255 "W I N G S   B A C K U P   &   S E T U P   T O O L"
  type_line 214 "$BRAND"
  printf '\033[38;5;196m  %s\033[0m\n\n' "$line"
  for ((n = 0; n <= w; n++)); do
    pct=$((n * 100 / w))
    # status text by percent - "Almost ready" only appears above 90%, together with the percentage
    if   ((pct > 90)); then stage="${stages[4]} - ${pct}%"
    elif ((pct >= 65)); then stage="${stages[3]}"
    elif ((pct >= 45)); then stage="${stages[2]}"
    elif ((pct >= 20)); then stage="${stages[1]}"
    else stage="${stages[0]}"; fi
    bar=""
    for ((i = 0; i < w; i++)); do
      if ((i < n)); then printf -v t '\033[38;5;%sm█' "${barcol[$((i * ${#barcol[@]} / w))]}"; bar+="$t"
      else bar+=$'\033[38;5;238m░'; fi
    done
    printf '\r  \033[38;5;208m%s\033[0m %s\033[0m \033[1m%3d%%\033[0m  \033[2m%-20s\033[0m' "${spins[n % 10]}" "$bar" "$pct" "$stage"
    sleep 0.07
  done
  printf '\r\033[K  \033[1;32m✔ %s - ready!\033[0m\n\n' "$msg"
  printf '\033[?25h'; trap - INT
}

# ---------------- LIVE PROGRESS PANEL ----------------
# progress_monitor PID TOTAL_BYTES LABEL PROBE [OK_MAX_EXIT_CODE]
#   PID   = background job started with & in THIS shell (the function waits for it)
#   TOTAL = total bytes (0 = unknown -> bouncing fire bar)
#   PROBE = io | file:/path | dir:/path | fd:N | none
#   probe none => compact 3-line fire spinner with elapsed time (for jobs with no size)
# Drawn on stderr. In a service / no terminal it writes a plain line to the log every 10 s.
# Returns the exit code of PID.
progress_monitor() {
  local pid=$1 total=${2:-0} label=${3:-Working} probe=${4:-none} okmax=${5:-0}
  local w=44 N=9 frame=0 CUR=0 lastB=0 speed=0 inst=0 alive=1 rc=0 dt NOW=0 ok=0
  local start lastS lastPrint tty=0 compact=0 tick=0.1 nb pos per
  local i j k c h p10=0 filled=0 left=0 eta=-1 avg el buf bar em1 em2 lab gr mx line lab_new
  local SP="" AV="" D="" T="" L="" E="" EL="" ETXT=""
  local -a hist=()
  local -a barcol=(52 88 124 160 196 202 208 214 220 226 220 214 208 202 196 160 124 88)
  local -a emch=(' ' ' ' '.' ':' '*' '^' '*')
  local -a emc=(0 0 124 160 196 208 226)
  local -a spk=(▁ ▂ ▃ ▄ ▅ ▆ ▇ █)
  local -a spc=(238 124 160 196 202 208 214 226)
  local -a spins=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
  nb=${#barcol[@]}
  [[ -t 2 ]] && tty=1
  ((tty)) || tick=1
  if [[ "$probe" == none ]]; then compact=1; N=3; fi
  label="${label:0:50}"
  _now; start=$NOW; lastS=$NOW; lastPrint=$NOW
  if ((tty)); then
    printf '\033[?25l' >&2
    for ((i = 0; i < N; i++)); do echo >&2; done
    trap 'kill "$pid" 2>/dev/null; printf "\033[?25h\n" >&2; exit 130' INT
  fi
  while :; do
    kill -0 "$pid" 2>/dev/null || alive=0
    _now
    # PM_LABELFILE: a helper can change the title while the job runs (for example the server that is being compressed)
    if [[ -n "${PM_LABELFILE:-}" && -r "$PM_LABELFILE" ]]; then lab_new="$(<"$PM_LABELFILE")"; [[ -n "$lab_new" ]] && label="${lab_new:0:50}"; fi
    if ((alive)); then
      if ((NOW - lastS >= 500000)); then
        _probe "$probe" "$pid"
        dt=$((NOW - lastS)); ((dt < 1)) && dt=1
        inst=$(( (CUR - lastB) * 1000000 / dt )); ((inst < 0)) && inst=0
        if ((speed == 0)); then speed=$inst; else speed=$(( (speed * 7 + inst * 3) / 10 )); fi
        lastB=$CUR; lastS=$NOW
        hist+=("$speed"); ((${#hist[@]} > 40)) && hist=("${hist[@]:1}")
      fi
    else
      wait "$pid" 2>/dev/null; rc=$?
      ((rc <= okmax)) && ok=1
      ((ok && total > 0)) && CUR=$total
    fi
    el=$(( (NOW - start) / 1000000 )); avg=$(( CUR * 1000000 / (NOW - start + 1) ))
    if ((total > 0)); then
      ((CUR > total)) && CUR=$total
      p10=$((CUR * 1000 / total)); filled=$((p10 * w / 1000)); left=$((total - CUR))
      if ((speed > 0)); then eta=$((left / speed)); else eta=-1; fi
    fi
    hb SP "$speed"; hb AV "$avg"; hb D "$CUR"; ht EL "$el"
    if ((total > 0)); then hb T "$total"; hb L "$left"; ht E "$eta"; printf -v ETXT '%d.%d%%' $((p10 / 10)) $((p10 % 10)); fi

    # ---- plain log line (service / no terminal / log file) ----
    if ((NOW - lastPrint >= 10000000 || !alive)) && { ((!tty)) || [[ -n "${PM_LOGFILE:-}" ]]; }; then
      if ((total > 0)); then line="$label: $ETXT ($D / $T) speed $SP/s ETA $E"
      else line="$label: $D done, speed $SP/s, elapsed $EL"; fi
      if [[ -n "${PM_LOGFILE:-}" ]]; then echo "[$(date '+%F %T')] $line" >> "$PM_LOGFILE"
      elif ((!tty)); then echo "$line" >&2; fi
      lastPrint=$NOW
    fi

    if ((tty)); then
      # ---- title with a white shine sweeping over the label ----
      lab=""; pos=$(( frame % (${#label} + 10) - 5 ))
      for ((i = 0; i < ${#label}; i++)); do
        if ((i >= pos && i < pos + 3)); then lab+=$'\033[1;38;5;231m'"${label:i:1}"
        else lab+=$'\033[1;38;5;214m'"${label:i:1}"; fi
      done
      # ---- flowing fire bar ----
      bar=""
      if ((total > 0)); then
        for ((i = 0; i < w; i++)); do
          if ((i < filled)); then
            if ((i == filled - 1 && alive)); then c=$(( frame % 2 ? 231 : 226 )); bar+=$'\033[1;38;5;'"$c"$'m▓'
            else c=${barcol[(i + frame) % nb]}; bar+=$'\033[38;5;'"$c"$'m█'; fi
          else bar+=$'\033[38;5;238m░'; fi
        done
      else
        per=$((2 * (w - 6))); pos=$((frame % per)); ((pos > w - 6)) && pos=$((per - pos))
        for ((i = 0; i < w; i++)); do
          if ((i >= pos && i < pos + 6)); then c=${barcol[(i + frame) % nb]}; bar+=$'\033[38;5;'"$c"$'m█'
          else bar+=$'\033[38;5;238m░'; fi
        done
      fi
      # ---- two rows of rising embers ----
      em1=""; em2=""
      for ((i = 0; i < w; i++)); do
        h=$(( (i * 37 + frame * 11 + (i * frame) % 13) % 7 ))
        if ((emc[h] == 0)); then em1+=' '; else em1+=$'\033[38;5;'"${emc[h]}"'m'"${emch[h]}"; fi
        h=$(( (i * 53 + frame * 7 + (i * frame) % 11 + 3) % 7 ))
        if ((emc[h] == 0)); then em2+=' '; else em2+=$'\033[38;5;'"${emc[h]}"'m'"${emch[h]}"; fi
      done
      buf=$'\033['"$N"$'A'
      buf+=$'\r\033[K  \033[1;38;5;'"${barcol[frame % nb]}"'m'"${spins[frame % 10]}"$'\033[0m '"$lab"$'\033[0m'
      if ((compact)); then buf+=$'  \033[2m'"$EL"$'\033[0m'; fi
      buf+=$'\n\r\033[K  '"$bar"$'\033[0m'
      if ((total > 0)); then buf+=$'  \033[1;97m'"$ETXT"$'\033[0m'; fi
      buf+=$'\n'
      if ((compact)); then
        buf+=$'\r\033[K  '"$em1"$'\033[0m\n'
      else
        # ---- speed sparkline ----
        gr=""; mx=1
        for k in "${hist[@]}"; do ((k > mx)) && mx=$k; done
        for k in "${hist[@]}"; do j=$((k * 7 / mx)); gr+=$'\033[38;5;'"${spc[j]}"'m'"${spk[j]}"; done
        if ((total > 0)); then
          buf+=$'\r\033[K  \033[38;5;214mDone  \033[0m: '"$D / $T"$'\n'
          buf+=$'\r\033[K  \033[38;5;214mLeft  \033[0m: '"$L"$'\n'
          buf+=$'\r\033[K  \033[38;5;214mSpeed \033[0m: '"$SP/s  (avg $AV/s)"$'\n'
          buf+=$'\r\033[K  \033[38;5;214mTime  \033[0m: ETA '"$E  |  elapsed $EL"$'\n'
        else
          buf+=$'\r\033[K  \033[38;5;214mDone  \033[0m: '"$D (total size unknown)"$'\n'
          buf+=$'\r\033[K  \033[38;5;214mLeft  \033[0m: -\n'
          buf+=$'\r\033[K  \033[38;5;214mSpeed \033[0m: '"$SP/s  (avg $AV/s)"$'\n'
          buf+=$'\r\033[K  \033[38;5;214mTime  \033[0m: elapsed '"$EL"$'\n'
        fi
        buf+=$'\r\033[K  \033[38;5;214mGraph \033[0m: '"$gr"$'\033[0m\n'
        buf+=$'\r\033[K  '"$em1"$'\033[0m\n'
        buf+=$'\r\033[K  '"$em2"$'\033[0m\n'
      fi
      printf '%s' "$buf" >&2
    fi
    ((alive)) || break
    frame=$((frame + 1)); sleep "$tick"
  done
  if ((tty)); then printf '\033[?25h' >&2; trap - INT; fi
  hb D "$CUR"; ht EL "$el"; hb AV "$avg"
  if ((ok)); then
    printf '  \033[1;32m✔ %s - finished: %s in %s (avg %s/s)\033[0m\n' "$label" "$D" "$EL" "$AV" >&2
    [[ -n "${PM_LOGFILE:-}" ]] && echo "[$(date '+%F %T')] $label: finished, $D in $EL" >> "$PM_LOGFILE"
  else
    printf '  \033[1;31m✘ %s - FAILED (exit code %s)\033[0m\n' "$label" "$rc" >&2
    [[ -n "${PM_LOGFILE:-}" ]] && echo "[$(date '+%F %T')] $label: FAILED (exit code $rc)" >> "$PM_LOGFILE"
  fi
  return $rc
}

# run_spin "Label" command args...   -> runs the command (output goes to the log) with the fire spinner
run_spin() {
  local label="$1" pid rc; shift
  "$@" >> "${DL_CMDLOG:-/var/log/wings-backup.log}" 2>&1 < /dev/null &
  pid=$!
  progress_monitor "$pid" 0 "$label" none; rc=$?
  return $rc
}

# download_tracked URL DEST -> curl download with size / % / speed / ETA
download_tracked() {
  local url="$1" dest="$2" size pid
  size="$(curl -sIL -A 'Mozilla/5.0' "$url" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="content-length:"{s=$2} END{print s+0}')"
  curl -fsSL -A 'Mozilla/5.0' -o "$dest" "$url" &
  pid=$!
  progress_monitor "$pid" "${size:-0}" "Downloading $(basename "$dest")" "file:$dest"
}

# demo: bash diablo-loader.sh
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  big_loading "Diablo loader demo"
  f="$(mktemp)"
  ( for _ in $(seq 1 120); do head -c 4194304 /dev/zero >> "$f"; sleep 0.1; done ) &
  progress_monitor $! $((120 * 4194304)) "Demo upload (simulated)" "file:$f"
  rm -f "$f"
  sleep 4 &
  progress_monitor $! 0 "Working (no size)" none
fi
EOF_LIB
if bash -n /usr/local/lib/diablo-loader.sh.new; then
  mv -f /usr/local/lib/diablo-loader.sh.new /usr/local/lib/diablo-loader.sh
else
  echo "Animation library is broken - installer stopped."; exit 1
fi
# shellcheck disable=SC1091
source /usr/local/lib/diablo-loader.sh
touch /var/log/wings-backup.log; DL_CMDLOG=/var/log/wings-backup.log

big_loading "Starting Wings Backup installer"

# ===== Detect whether auto backup is already running. If it is, it is KEPT running (timer is not touched) =====
WAS_ON=0; BUSY=0
LOOP_RE='^(/usr/bin/)?bash /usr/local/bin/wings-backup\.sh loop$'
if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
  systemctl is-active --quiet wings-autobackup 2>/dev/null && WAS_ON=1
fi
if [ -f /run/wings-backup.pid ] && kill -0 "$(cat /run/wings-backup.pid 2>/dev/null)" 2>/dev/null; then WAS_ON=1; fi
pgrep -f "$LOOP_RE" >/dev/null 2>&1 && WAS_ON=1
grep -q '^RUNNING=1' /var/lib/wings-backup.state 2>/dev/null && [ "$WAS_ON" = 1 ] && BUSY=1
rm -f /etc/wings-backup.conf
if [ "$WAS_ON" = 1 ]; then echo "Auto backup is running ✅ - it will stay ON (the timer is not reset)."; else echo "Auto backup is not running."; fi
for c in curl python3 zstd; do
  command -v "$c" >/dev/null 2>&1 || run_spin "Installing $c" bash -c "apt-get update && apt-get install -y $c"
done

cat > /usr/local/bin/wings-backup.sh.new <<'EOF_TOOL'
#!/usr/bin/env bash
set -uo pipefail

# ====== SETTINGS ======
# The Discord webhook and the Gofile API token are asked when you turn Auto Backup ON (menu 1).
# Channel Settings -> Integrations -> Webhooks -> New Webhook -> Copy Webhook URL
DISCORD_WEBHOOK_URL=""   # saved in /etc/wings-backup.webhook
# If the channel is a thread/forum post, put its ID here, otherwise leave it empty
DISCORD_THREAD_ID=""
GOFILE_TOKEN=""          # saved in /etc/wings-backup.gofile
INTERVAL="${WB_INTERVAL:-}"                 # empty = the value chosen in the menu (saved) or the default 15 min
GOFILE_UPLOAD_URL="${WB_GOFILE_UPLOAD_URL:-https://upload.gofile.io/uploadfile}"
BACKUP_DIR="/var/backups/wings-backup"     # only archive files are created here
BACKUP_PATHS="/etc/pterodactyl /var/lib/pterodactyl /usr/local/bin/wings /etc/systemd/system/wings.service"
# ================================================
BRAND="Created & Developed by lord_diablo"
WEBHOOK_FILE="/etc/wings-backup.webhook"
[[ -s "$WEBHOOK_FILE" ]] && DISCORD_WEBHOOK_URL="$(head -n1 "$WEBHOOK_FILE" | tr -d '\r\n ')"
GOFILE_FILE="/etc/wings-backup.gofile"
[[ -s "$GOFILE_FILE" ]] && GOFILE_TOKEN="$(head -n1 "$GOFILE_FILE" | tr -d '\r\n ')"

LOG_FILE="/var/log/wings-backup.log"
PID_FILE="/run/wings-backup.pid"
LOCK_FILE="/run/wings-backup.lock"
UNIT="wings-autobackup"
HIST_FILE="/var/lib/wings-backup.history"   # one line per backup (menu 24)
STATE_FILE="/var/lib/wings-backup.state"   # timer + counter are saved here (resumes after a reboot/reinstall)
HOST="$(hostname)"
SELF="$(readlink -f "$0")"
DATA_DIR="/var/lib/pterodactyl/volumes"

mkdir -p "$BACKUP_DIR"; touch "$LOG_FILE"

# Diablo animation + live progress library (logo, fire bar, % / size / speed / ETA)
DL_LIB="/usr/local/lib/diablo-loader.sh"
[[ -r "$DL_LIB" ]] || { echo "Missing $DL_LIB - run the installer again (sudo bash wings-backup-install.sh)"; exit 1; }
PM_LOGFILE="$LOG_FILE"; DL_CMDLOG="$LOG_FILE"
# shellcheck disable=SC1090
source "$DL_LIB"

log() {
  local line="[$(date '+%F %T')] $*"
  echo "$line" >> "$LOG_FILE"
  [[ -t 2 ]] && echo "$line" >&2
  return 0
}

# ---------------- STATE (for resuming) ----------------
state_get() { [[ -f "$STATE_FILE" ]] && sed -n "s/^$1=//p" "$STATE_FILE" | tail -1; }
state_set() {
  local tmp; tmp="$(mktemp)"
  { [[ -f "$STATE_FILE" ]] && grep -v "^$1=" "$STATE_FILE"; echo "$1=$2"; } > "$tmp" 2>/dev/null
  mv -f "$tmp" "$STATE_FILE"; chmod 600 "$STATE_FILE" 2>/dev/null; return 0
}
state_del() { [[ -f "$STATE_FILE" ]] && sed -i "/^$1=/d" "$STATE_FILE"; return 0; }

# Interval (seconds): WB_INTERVAL > saved (chosen in the menu) > default 900 (15 min)
if [[ ! "$INTERVAL" =~ ^[0-9]+$ ]]; then
  INTERVAL="$(state_get INTERVAL)"
  [[ "$INTERVAL" =~ ^[0-9]+$ ]] || INTERVAL=900
fi
((INTERVAL > 0)) || INTERVAL=900
iv_txt() { if ((INTERVAL % 60 == 0)); then echo "$((INTERVAL / 60)) min"; else echo "${INTERVAL}s"; fi; }

have_systemd() { command -v systemctl >/dev/null 2>&1 && [[ -d /run/systemd/system ]]; }

discord_send() {
  local payload code url="$DISCORD_WEBHOOK_URL"
  if [[ "$url" == PASTE_* || -z "$url" ]]; then log "Discord webhook is not set (run: wingsbackup webhook)"; return 1; fi
  [[ -n "$DISCORD_THREAD_ID" ]] && url="${url}?thread_id=${DISCORD_THREAD_ID}"
  payload=$(python3 -c 'import json,sys; print(json.dumps({"content": sys.argv[1][:1900]}))' "$1")
  code=$(curl -sS --max-time 30 -o /dev/null -w '%{http_code}' \
    -H "Content-Type: application/json" -d "$payload" "$url") || code=000
  if [[ "$code" == "200" || "$code" == "204" ]]; then log "Discord message sent"; return 0; fi
  log "Discord send FAILED (HTTP $code)"; return 1
}

# ---------------- DISCORD WEBHOOK (register + verify first) ----------------
# Sends a test message. Success = HTTP 200/204. The code is left in WH_CODE.
webhook_probe() {
  local url="$1" payload
  [[ -n "$DISCORD_THREAD_ID" ]] && url="${url}?thread_id=${DISCORD_THREAD_ID}"
  payload=$(python3 -c 'import json,sys; print(json.dumps({"content": sys.argv[1]}))' "✅ Wings backup: webhook test from \`$HOST\` ($(date '+%F %T'))")
  WH_CODE=$(curl -sS --max-time 20 -o /dev/null -w '%{http_code}' -H "Content-Type: application/json" -d "$payload" "$url" 2>/dev/null) || WH_CODE=000
  [[ "$WH_CODE" == "200" || "$WH_CODE" == "204" ]]
}

# Ask for the webhook link -> verify with a test message -> save only then. Asks again if it is wrong.
webhook_setup() {
  local url cur="$DISCORD_WEBHOOK_URL" n ok why
  while true; do
    echo ""; echo "=========== Discord Webhook ==========="
    if [[ -n "$cur" ]]; then
      echo "Saved webhook: ${cur:0:45}...${cur: -6}"
      read -r -p "Paste webhook link (Enter = keep saved): " url || return 1
      [[ -z "${url//[[:space:]]/}" ]] && url="$cur"
    else
      read -r -p "Paste your Discord webhook link: " url || return 1
    fi
    url="${url//[[:space:]]/}"
    if [[ -z "$url" ]]; then echo "Webhook link is required."; continue; fi
    if [[ ! "$url" =~ ^https://(discord|discordapp)\.com/api/webhooks/[0-9]+/[A-Za-z0-9_-]+$ ]]; then
      echo "❌ This is not a Discord webhook link (it must look like https://discord.com/api/webhooks/<id>/<token>). Check it and paste again."
      continue
    fi
    ok=0
    for n in 1 2; do
      echo "Verifying webhook (try $n/2): sending a test message...  [$BRAND]"
      if webhook_probe "$url"; then log "Webhook verify try $n/2: OK (HTTP $WH_CODE)"; ok=1; break; fi
      log "Webhook verify try $n/2: FAILED (HTTP $WH_CODE)"
      echo "   test message did not go (HTTP $WH_CODE)"
      ((n < 2)) && sleep 3
    done
    if ((ok)); then
      printf '%s\n' "$url" > "$WEBHOOK_FILE"; chmod 600 "$WEBHOOK_FILE"
      DISCORD_WEBHOOK_URL="$url"; cur="$url"
      echo "✅ Webhook verified - the test message was delivered to your channel (check Discord). Webhook saved."
      return 0
    fi
    case "$WH_CODE" in
      404) why="the webhook does not exist (deleted or wrong link)." ;;
      401|403) why="the webhook token is wrong or no longer valid." ;;
      429) why="Discord is rate-limiting right now - wait a minute." ;;
      000) why="no connection to Discord from this VPS." ;;
      *) why="Discord refused it." ;;
    esac
    echo "❌ Webhook is NOT working: $why"
    echo "   Please check the link and paste it again."
    cur=""
  done
}

# ---------------- GOFILE API TOKEN (register + verify) ----------------
# Asks Gofile who owns the token. rc 0 = valid, 1 = rejected, 2 = no connection. Info in GF_MSG / GF_ID.
gofile_probe() {
  local t="$1" resp
  GF_MSG=""; GF_ID=""
  resp="$(curl -sS --max-time 20 -H "Authorization: Bearer $t" "https://api.gofile.io/accounts/getid" 2>&1)" \
    || { GF_MSG="no connection to Gofile (${resp:0:120})"; return 2; }
  GF_ID="$(printf '%s' "$resp" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d.get("status")=="ok"; print(d["data"]["id"])' 2>/dev/null)"
  [[ -n "$GF_ID" ]] && return 0
  GF_MSG="${resp:0:160}"; return 1
}

gofile_setup() {
  local tok cur="$GOFILE_TOKEN" n rc
  while true; do
    echo ""; echo "=========== Gofile API Token ==========="
    echo "Backups are uploaded to YOUR Gofile account. How to get the API token:"
    echo "  1) Open https://gofile.io in your browser and log in (\"Sign in with Google\" works)."
    echo "  2) Open your profile / account page (top-right corner)."
    echo "  3) The API token is shown on that page (side of the page) - copy it."
    echo "  4) Paste it here."
    if [[ -n "$cur" ]]; then
      echo "Saved token: ${cur:0:6}...${cur: -4}"
      read -r -p "Paste API token (Enter = keep saved): " tok || return 1
      [[ -z "${tok//[[:space:]]/}" ]] && tok="$cur"
    else
      read -r -p "Paste your Gofile API token: " tok || return 1
    fi
    tok="${tok//[[:space:]]/}"
    if [[ -z "$tok" ]]; then echo "API token is required."; continue; fi
    if [[ ! "$tok" =~ ^[A-Za-z0-9]{16,64}$ ]]; then
      echo "❌ This does not look like a Gofile API token (letters and numbers only, no spaces). Check it and paste again."; cur=""; continue
    fi
    rc=1
    for n in 1 2; do
      echo "Verifying API token (try $n/2)...  [$BRAND]"
      gofile_probe "$tok"; rc=$?
      log "Gofile token verify try $n/2: rc=$rc ${GF_MSG:+($GF_MSG)}"
      ((rc == 0)) && break
      echo "   not accepted: ${GF_MSG:-unknown error}"
      ((n < 2)) && sleep 3
    done
    if ((rc == 0)); then
      printf '%s\n' "$tok" > "$GOFILE_FILE"; chmod 600 "$GOFILE_FILE"
      GOFILE_TOKEN="$tok"; cur="$tok"
      echo "✅ Gofile API token verified (account id: $GF_ID). Token saved."
      return 0
    fi
    if ((rc == 2)); then echo "❌ Could not reach Gofile from this VPS. Check the VPS internet connection and try again."
    else echo "❌ Gofile rejected this API token (wrong or expired). Copy it again from your Gofile profile page and paste it again."; fi
    cur=""
  done
}

# Asked when Auto Backup is turned ON (menu 1) and before a test backup (menu 9):
# big loading animation, then the Discord webhook and the Gofile token (only if not saved yet).
ensure_credentials() {
  big_loading "Loading verification"
  if [[ -n "$DISCORD_WEBHOOK_URL" && "$DISCORD_WEBHOOK_URL" != PASTE_* ]]; then
    echo "✅ Discord webhook: saved (change it later with: w)"
  else
    if [[ ! -t 0 ]]; then echo "❌ Discord webhook is not set. Run: wingsbackup webhook"; return 1; fi
    echo "Step 1/2 - Discord webhook verification"
    webhook_setup || return 1
  fi
  if [[ -n "$GOFILE_TOKEN" ]]; then
    echo "✅ Gofile API token: saved (change it later with: g)"
  else
    if [[ ! -t 0 ]]; then echo "❌ Gofile API token is not set. Run: wingsbackup gofile"; return 1; fi
    echo "Step 2/2 - Gofile API token verification"
    gofile_setup || return 1
  fi
  return 0
}

# Gofile upload: 3 tries, LIVE progress panel (% / size / speed / ETA), the real error in the log
upload_gofile() {
  local f="$1" resp link n tmp prog pid rc total
  if [[ -z "$GOFILE_TOKEN" ]]; then log "Gofile API token is not set (run: wingsbackup gofile)"; return 1; fi
  tmp="$(mktemp)"; prog="$(mktemp)"; total="$(stat -c%s "$f" 2>/dev/null || echo 0)"
  for n in 1 2 3; do
    : > "$prog"; : > "$tmp"
    curl -sS --connect-timeout 30 --speed-limit 1024 --speed-time 300 \
      -H "Authorization: Bearer $GOFILE_TOKEN" \
      -F "file=@$f" -o "$tmp" "$GOFILE_UPLOAD_URL" 2> "$prog" 9>&- &
    pid=$!
    progress_monitor "$pid" "$total" "Uploading to Gofile (try $n/3)" io; rc=$?
    resp="$(cat "$tmp")"
    link=$(printf '%s' "$resp" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d.get("status")=="ok"; print(d["data"]["downloadPage"])' 2>/dev/null)
    if ((rc == 0)) && [[ -n "$link" ]]; then rm -f "$tmp" "$prog"; echo "$link"; return 0; fi
    log "Gofile upload try $n failed: ${resp:0:200} $(tail -c 200 "$prog")"
    sleep 15
  done
  rm -f "$tmp" "$prog"
  return 1
}

# Deletes only the old archives in the backup folder. It never touches the main Wings data.
cleanup_zips() {
  [[ -n "$BACKUP_DIR" && "$BACKUP_DIR" != "/" && -d "$BACKUP_DIR" ]] || return 0
  find "$BACKUP_DIR" -maxdepth 1 -type f \( -name '*-wings-*.tar.zst' -o -name '*-wings-*.tar.gz' \) -delete 2>/dev/null
}

# ---------------- WINGS CHECK ----------------
wings_check() {
  local svc servers size p
  if [[ -f /etc/pterodactyl/config.yml ]]; then
    p="$(awk '/^[[:space:]]*data:/{print $2; exit}' /etc/pterodactyl/config.yml 2>/dev/null | tr -d "\"'\r")"
    [[ -n "$p" && -d "$p" ]] && DATA_DIR="$p"
  fi
  if [[ ! -d "$DATA_DIR" ]]; then
    WCHECK_MSG="❌ Wings data not found ($DATA_DIR) on \`$HOST\`"; return 1
  fi
  servers="$(ls -1 "$DATA_DIR" 2>/dev/null | wc -l)"
  size="$(du -sh "$DATA_DIR" 2>/dev/null | awk '{print $1}')"
  if have_systemd && systemctl is-active --quiet wings 2>/dev/null; then svc="running ✅ (systemd)"
  elif pgrep -x wings >/dev/null 2>&1; then svc="running ✅ (process)"
  else svc="NOT running ⚠️ (no service/process found, but the backup will still be made since the data exists)"; fi
  WCHECK_MSG="🔎 **Wings check** — \`$HOST\`
**Wings service:** $svc
**Servers:** $servers  |  **Data size:** $size  |  **Path:** \`$DATA_DIR\`"
  return 0
}

# ---------------- BACKUP HISTORY + SERVER LIST ----------------
# One line per backup attempt in $HIST_FILE:  time|ok or fail|number|bytes|seconds|note|link
hist_add() {
  local res="$1" num="${2:-0}" bytes="${3:-0}" secs="${4:-0}" note="${5:-}" link="${6:-}"
  note="${note//|/ }"
  printf '%s|%s|%s|%s|%s|%s|%s\n' "$(date +%s)" "$res" "$num" "$bytes" "$secs" "$note" "$link" >> "$HIST_FILE" 2>/dev/null
  if [[ -f "$HIST_FILE" ]] && (( $(wc -l < "$HIST_FILE") > 300 )); then
    tail -n 200 "$HIST_FILE" > "$HIST_FILE.tmp" && mv -f "$HIST_FILE.tmp" "$HIST_FILE"
  fi
  return 0
}

SRV_NAME=(); SRV_SIZE=()
# srv_scan: size of every server folder in the Wings data folder, biggest first (fills SRV_NAME / SRV_SIZE)
srv_scan() {
  local sz nm
  SRV_NAME=(); SRV_SIZE=()
  [[ -d "$DATA_DIR" ]] || return 1
  while IFS=$'\t' read -r sz nm; do
    [[ "${nm%/}" == "${DATA_DIR%/}" ]] && continue
    SRV_NAME+=("${nm##*/}"); SRV_SIZE+=("$sz")
  done < <(du -b --max-depth=1 "$DATA_DIR" 2>/dev/null | sort -rn)
  ((${#SRV_NAME[@]} > 0))
}

# servers_table [LIMIT]: server folders with a size bar (run srv_scan first). Names are the short server id.
servers_table() {
  local lim="${1:-8}" i k n max sz filled w=18 b tot=0 col
  local -a g=(46 82 118 190 226 214 208 202 196)
  n=${#SRV_NAME[@]}
  ((n > 0)) || { echo "  (no server folders found in $DATA_DIR)"; return 0; }
  max=${SRV_SIZE[0]}; ((max < 1)) && max=1
  for ((i = 0; i < n; i++)); do tot=$((tot + SRV_SIZE[i])); done
  for ((i = 0; i < n && i < lim; i++)); do
    hb sz "${SRV_SIZE[i]}"
    filled=$(( SRV_SIZE[i] * w / max )); ((filled < 1)) && filled=1
    col=${g[filled * 8 / w]}; b=""
    for ((k = 0; k < w; k++)); do
      if [[ -t 1 ]]; then
        if ((k < filled)); then b+=$'\033[38;5;'"$col"$'m█'; else b+=$'\033[38;5;238m░'; fi
      else
        if ((k < filled)); then b+='#'; else b+='.'; fi
      fi
    done
    [[ -t 1 ]] && b+=$'\033[0m'
    printf '  %-9s %s %10s\n' "${SRV_NAME[i]:0:8}" "$b" "$sz"
  done
  ((n > lim)) && echo "  ... and $((n - lim)) more server(s)"
  hb sz "$tot"; echo "  Total: $n server(s), $sz"
}

# srv_watch TAR_PID LABELFILE TOTAL: while tar runs, writes the server it is reading right now into the progress title
srv_watch() {
  local pid="$1" lf="$2" tot="$3" base="${DATA_DIR%/}/" f t rel s cur last="" dn=0
  while kill -0 "$pid" 2>/dev/null; do
    cur=""
    for f in /proc/"$pid"/fd/*; do
      t="$(readlink "$f" 2>/dev/null)" || continue
      case "$t" in "$base"*) rel="${t#"$base"}"; s="${rel%%/*}"; [[ -n "$s" ]] && cur="$s" ;; esac
    done
    if [[ -n "$cur" && "$cur" != "$last" ]]; then
      if [[ -n "$last" ]]; then dn=$((dn + 1)); echo "[$(date '+%F %T')] Server compressed: ${last:0:8} ($dn of $tot done)" >> "$LOG_FILE"; fi
      last="$cur"
      printf '%s' "Compressing ${cur:0:8} ($dn/$tot done)" > "$lf.tmp" && mv -f "$lf.tmp" "$lf"
    fi
    sleep 1
  done
}

# ---------------- BACKUP ----------------
# Prints the size (bytes) the archive will read: given paths minus the excluded folders. Shows a fire spinner.
measure_size() {
  local tmp pid t n ex p
  tmp="$(mktemp)"
  ( du -sb "$@" 2>/dev/null | awk '{s+=$1} END{print s+0}' > "$tmp" ) 9>&- &
  pid=$!
  progress_monitor "$pid" 0 "Measuring Wings data size" none >&2
  t="$(cat "$tmp" 2>/dev/null)"; rm -f "$tmp"; t="${t:-0}"
  for ex in /var/lib/pterodactyl/backups /var/lib/pterodactyl/archives "$BACKUP_DIR"; do
    [[ -d "$ex" ]] || continue
    for p in "$@"; do
      if [[ "$ex" == "$p"/* ]]; then n="$(du -sb "$ex" 2>/dev/null | cut -f1)"; t=$((t - ${n:-0})); break; fi
    done
  done
  ((t < 0)) && t=0
  echo "$t"
}

run_backup() {
  exec 9>"$LOCK_FILE"
  flock -n 9 || { log "A backup is already running, skipping"; return 2; }

  local ts out ext paths=() missing=() p rc size link comp cnt total tsz asz t_start ttot tc tu tcmp tupl spd pct tpid wpid lf si sl sz
  ts="$(date -u +%Y%m%d-%H%M%S)"; t_start=$SECONDS
  cnt="$(state_get COUNT)"; cnt=$(( ${cnt:-0} + 1 ))   # the number of this backup

  if compgen -G "$BACKUP_DIR/*-wings-*.tar.*" >/dev/null; then log "An old archive was found in $BACKUP_DIR -> deleting it before the new backup"; fi
  cleanup_zips   # remove leftover incomplete/failed archives (to save storage)

  wings_check >/dev/null 2>&1
  for p in $BACKUP_PATHS "$DATA_DIR"; do
    [[ -e "$p" ]] || { missing+=("$p"); continue; }
    case " ${paths[*]:-} " in *" $p "*) continue ;; esac
    # if DATA_DIR is inside /var/lib/pterodactyl, do not add it again
    if [[ "$p" == "$DATA_DIR" && "$DATA_DIR" == /var/lib/pterodactyl/* ]]; then continue; fi
    paths+=("$p")
  done
  if ((${#paths[@]} == 0)); then
    log "No Wings files found"; hist_add fail 0 0 0 "no Wings files found"; flock -u 9; return 1
  fi

  if command -v zstd >/dev/null 2>&1; then comp=(-I zstd); ext="tar.zst"; else comp=(-z); ext="tar.gz"; fi
  out="$BACKUP_DIR/${HOST}-wings-$ts.$ext"
  log "=== Backup #$cnt start -> $out ==="
  if [[ -t 1 ]]; then
    fire_line 44; glow_line "Backup #$cnt - Wings to Gofile"; fire_line 44
    echo "  📁 Included : ${paths[*]}"
    echo "  ⛔ Skipped  : /var/lib/pterodactyl/backups, /var/lib/pterodactyl/archives, $BACKUP_DIR (old backups, to keep the size small)"
    ((${#missing[@]})) && echo "  ⚠️  Not found (skipped): ${missing[*]}"
    step_bar 1 4 "Scanning servers + measuring data"
  fi
  srv_scan
  if ((${#SRV_NAME[@]} > 0)); then
    sl=""; for ((si = 0; si < ${#SRV_NAME[@]} && si < 12; si++)); do hb sz "${SRV_SIZE[si]}"; sl+="${SRV_NAME[si]:0:8}($sz) "; done
    echo "[$(date '+%F %T')] Servers in this backup (${#SRV_NAME[@]}): $sl" >> "$LOG_FILE"
    if [[ -t 1 ]]; then echo "  🖥️  Servers in this backup: ${#SRV_NAME[@]}"; servers_table 8; echo ""; fi
  fi
  total="$(measure_size "${paths[@]}")"
  hb tsz "${total:-0}"
  if [[ -t 1 ]]; then echo "  📂 Data to read: $tsz in ${#paths[@]} folder(s)"; step_bar 2 4 "Compressing ($ext)"; fi
  tc=$SECONDS
  log "Creating archive (compressing Wings files, about $tsz to read)..."

  tar "${comp[@]}" -cpf "$out" \
    --exclude="/var/lib/pterodactyl/backups" \
    --exclude="/var/lib/pterodactyl/archives" \
    --exclude="$BACKUP_DIR" \
    "${paths[@]}" >> "$LOG_FILE" 2>&1 9>&- &
  tpid=$!
  lf=""
  if ((${#SRV_NAME[@]} > 0)); then
    lf="$(mktemp)"; : > "$lf"
    srv_watch "$tpid" "$lf" "${#SRV_NAME[@]}" 9>&- &
    wpid=$!
  fi
  PM_LABELFILE="$lf" progress_monitor "$tpid" "${total:-0}" "Compressing Wings files ($ext)" io 1; rc=$?
  if [[ -n "$lf" ]]; then kill "$wpid" 2>/dev/null; wait "$wpid" 2>/dev/null; rm -f "$lf" "$lf.tmp"; fi
  if ((rc > 1)) || [[ ! -s "$out" ]]; then
    log "tar FAILED (rc=$rc)"; hist_add fail 0 0 $((SECONDS - t_start)) "compression failed (tar exit $rc)"; ui big_cross "Compression failed"; discord_send "❌ Wings backup failed on \`$HOST\` ($ts) — tar error, see log: $LOG_FILE"
    rm -f -- "$out"; flock -u 9; return 1
  fi
  size="$(du -h "$out" | awk '{print $1}')"; asz="$(stat -c%s "$out" 2>/dev/null)"
  ht tcmp $((SECONDS - tc)); pct=0; ((${total:-0} > 0 && ${asz:-0} > 0)) && pct=$((asz * 100 / total))
  if [[ -t 1 ]]; then echo "  ✅ Archive ready: $size (${pct}% of the original, took $tcmp)"; step_bar 3 4 "Uploading to Gofile"; echo "     📤 File    : ${out##*/}"; echo "     📦 Size    : $size    🖥️  Servers inside: ${#SRV_NAME[@]}"; fi
  log "Archive ready: $out ($size). Starting Gofile upload..."
  tu=$SECONDS

  if link="$(upload_gofile "$out")"; then
    log "Uploaded: $link"
    ht tupl $((SECONDS - tu)); hb spd $(( ${asz:-0} / (SECONDS - tu > 0 ? SECONDS - tu : 1) ))
    if [[ -t 1 ]]; then echo "  ✅ Uploaded $size in $tupl (average $spd/s)"; step_bar 4 4 "Cleaning up + Discord message"; fi
    state_set COUNT "$cnt"; state_set LAST "$(date +%s)"; state_set LASTLINK "$link"; state_set LASTSIZE "${asz:-0}"
    hist_add ok "$cnt" "${asz:-0}" $((SECONDS - t_start)) "${#SRV_NAME[@]} server(s)" "$link"
    rm -f -- "$out"      # only the archive we created is deleted, never the Wings data
    log "Local archive deleted (Wings data is safe)"
    if [[ -t 1 ]]; then
      ht ttot $((SECONDS - t_start))
      echo ""
      big_tick "Backup #$cnt uploaded to Gofile"
      confetti
      echo "=========== Backup #$cnt finished ==========="
      echo "  🔗 Gofile link : $link"
      echo "  📦 Size        : $size"
      echo "  🖥️  Servers     : ${#SRV_NAME[@]}"
      echo "  ⏱️  Total time  : $ttot"
      echo "  💬 The same link was sent to Discord."
      echo "  🔍 To test this backup: menu 17 (downloads it and checks it, nothing is restored)."
    fi
    discord_send "✅ **Wings backup #$cnt ready** — \`$HOST\`
**Size:** $size  |  **Time (UTC):** $ts
**Gofile link:** $link
🗑️ Archive deleted from the VPS (Wings data is safe)."
  else
    log "Upload failed - archive kept: $out"
    hist_add fail 0 "${asz:-0}" $((SECONDS - t_start)) "Gofile upload failed (archive kept on the VPS)"
    if [[ -t 1 ]]; then ht ttot $((SECONDS - t_start)); echo ""; big_cross "Upload failed"; echo "❌ Upload failed after $ttot. The archive is kept at $out (see the log: menu 8)."; fi
    discord_send "❌ Gofile upload failed on \`$HOST\` ($ts, $size). Archive is kept on the VPS: \`$out\` (it is deleted before the next backup). Log: $LOG_FILE"
  fi

  flock -u 9
  log "=== Backup #$cnt end ==="
  [[ -n "${link:-}" ]]
}

loop() {
  exec 7>"/run/wings-backup.loop.lock"
  flock -w 20 7 || { log "Auto backup loop is already running, closing the new one"; exit 0; }
  echo $$ > "$PID_FILE"
  trap 'rm -f "$PID_FILE"; exit 0' TERM INT
  local next now saved running sv iv sl shown
  now=$(date +%s)
  saved="$(state_get NEXT)"; running="$(state_get RUNNING)"
  log "Auto backup loop started (every ${INTERVAL}s)"
  # ---- DETECT: where it stopped last time ----
  if [[ "$running" == "1" ]]; then
    log "The last backup was interrupted -> restarting it now"; next=$now
  elif [[ "$saved" =~ ^[0-9]+$ ]]; then
    next=$saved
    if ((next <= now)); then log "The saved timer time has already passed -> backing up now"; next=$now
    else log "Timer resumed: next backup at $(date -d "@$next" '+%F %T')"; fi
  else
    next=$(( now + INTERVAL ))     # brand-new start: the first backup comes AFTER one interval
    log "New timer started"
  fi
  state_set NEXT "$next"
  while true; do
    # wait until the next backup time. The saved timer and interval are re-read every few seconds,
    # so changing the time (menu i) works while auto backup keeps running - no restart needed.
    shown=0
    while :; do
      now=$(date +%s)
      sv="$(state_get NEXT)"; [[ "$sv" =~ ^[0-9]+$ ]] && next=$sv
      iv="$(state_get INTERVAL)"; [[ "$iv" =~ ^[0-9]+$ ]] && ((iv > 0)) && INTERVAL=$iv
      ((next <= now)) && break
      if ((next != shown)); then log "Next backup at $(date -d "@$next" '+%F %T') (interval ${INTERVAL}s)"; shown=$next; fi
      sl=$((next - now)); ((sl > 15)) && sl=15
      sleep "$sl" 7>&- & wait $!
    done
    next=$((next + INTERVAL))
    state_set NEXT "$next"; state_set RUNNING 1
    run_backup || log "This backup did not complete, will try again next time (auto backup is still ON)"
    state_set RUNNING 0
    iv="$(state_get INTERVAL)"; [[ "$iv" =~ ^[0-9]+$ ]] && ((iv > 0)) && INTERVAL=$iv
    now=$(date +%s)
    if [[ "$(state_get RESCHED)" == "1" ]]; then
      state_del RESCHED; next=$((now + INTERVAL))
      log "Backup time was changed -> the new interval (${INTERVAL}s) starts now"
    else
      ((next < now)) && next=$now
    fi
    state_set NEXT "$next"
  done
}


# ---------------- KILL HELPERS ----------------
LOOP_RE='^(/usr/bin/)?bash /usr/local/bin/wings-backup\.sh loop$'
tree_pids() { local c; echo "$1"; for c in $(pgrep -P "$1" 2>/dev/null); do tree_pids "$c"; done; }

# Stops the running loop together with its curl/tar/sleep children (even in the middle of an upload).
# Return 0 = something was running and was stopped, 1 = nothing was running
kill_loops() {
  local pids p all="" i
  pids="$( { [[ -f "$PID_FILE" ]] && cat "$PID_FILE"; pgrep -f "$LOOP_RE"; } 2>/dev/null | sort -u )"
  for p in $pids; do
    [[ "$p" == "$$" ]] && continue
    kill -0 "$p" 2>/dev/null || continue
    all="$all $(tree_pids "$p" | tr '\n' ' ')"
  done
  if [[ -n "${all// /}" ]]; then
    kill -TERM $all 2>/dev/null
    for i in 1 2 3 4 5; do sleep 1; kill -0 $all 2>/dev/null || break; done
    kill -KILL $all 2>/dev/null
    rm -f "$PID_FILE" /run/wings-backup.loop.lock
    return 0
  fi
  rm -f "$PID_FILE" /run/wings-backup.loop.lock
  return 1
}

auto_alive() {
  if have_systemd && systemctl is-active --quiet "$UNIT" 2>/dev/null; then return 0; fi
  [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null
}

follow_logs() {
  echo ""
  echo "---- Live logs (press Ctrl+C to leave; the backup keeps running in the background) ----"
  trap 'echo; echo "You left the logs. Auto backup keeps running in the background (to stop it: wingsbackup stop)."; exit 0' INT
  tail -n 15 -f "$LOG_FILE"
}

# $1 = minutes. Saved (stays the same after a reboot/service restart)
set_interval() {
  local new=$(( $1 * 60 ))
  ((new != INTERVAL)) && state_del NEXT     # interval changed -> the timer starts fresh with the new minutes
  INTERVAL=$new; state_set INTERVAL "$new"
  echo "✅ Auto backup will run every $1 minutes."
}

# When turning auto backup ON, asks how many minutes between backups (Enter = previous/default)
ask_interval() {
  local cur m
  cur=$(( INTERVAL / 60 )); ((cur < 1)) && cur=1
  while true; do
    read -r -p "Auto backup every how many minutes? (Enter = ${cur} min): " m || return 1
    m="${m//[[:space:]]/}"; [[ -z "$m" ]] && m="$cur"
    if [[ "$m" =~ ^[0-9]+$ ]] && ((m >= 1 && m <= 10080)); then break; fi
    echo "Enter a number only (between 1 and 10080 minutes)."
  done
  set_interval "$m"
}

start_auto() {
  local follow=1; [[ "${1:-}" == "nofollow" ]] && follow=0
  if auto_alive || pgrep -f "$LOOP_RE" >/dev/null 2>&1; then
    echo "Auto backup was already running -> restarting it (the timer continues from where it was)..."
    stop_auto keep >/dev/null
  fi
  echo "Checking Wings..."
  if ! wings_check; then
    echo "$WCHECK_MSG"; discord_send "$WCHECK_MSG"; echo "Auto backup did not start."; return 1
  fi
  echo "$WCHECK_MSG"
  discord_send "$WCHECK_MSG
⏱️ Auto backup ON - a backup every $(iv_txt)."
  if ((follow)); then for i in 5 4 3 2 1; do printf "Timer start in %s...\r" "$i"; sleep 1; done; echo ""; fi

  if have_systemd; then
    cat > "/etc/systemd/system/$UNIT.service" <<UNITEOF
[Unit]
Description=Wings auto backup (every ${INTERVAL}s)
After=network-online.target
StartLimitIntervalSec=0

[Service]
ExecStart=$SELF loop
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
UNITEOF
    systemctl daemon-reload
    systemctl enable "$UNIT" >/dev/null 2>&1
    systemctl restart "$UNIT" >/dev/null 2>&1
    echo "Background service started (it also survives a reboot)..."
  else
    setsid nohup "$SELF" loop >/dev/null 2>&1 &
    echo "Started in the background..."
  fi
  sleep 3
  if ! auto_alive; then
    echo "❌ Auto backup did NOT start. Log: $LOG_FILE"; tail -n 10 "$LOG_FILE"
    discord_send "❌ Auto backup did not start on \`$HOST\`"; return 1
  fi
  echo "✅ Auto backup is running in the background (every $(iv_txt), also after a reboot)."
  big_tick "Auto backup is ON - every $(iv_txt)"
  ((follow)) && follow_logs
  return 0
}

stop_auto() {
  local was=0
  if have_systemd && [[ -f "/etc/systemd/system/$UNIT.service" ]]; then
    systemctl is-active --quiet "$UNIT" 2>/dev/null && was=1
    systemctl disable --now "$UNIT" >/dev/null 2>&1
  fi
  kill_loops && was=1          # also clean up any leftover loop / running upload
  [[ "${1:-}" == "keep" ]] || { state_del NEXT; state_del RUNNING; state_del RESCHED; }   # real OFF: timer reset; use keep if the timer must resume on restart
  if ((was)); then echo "Auto backup OFF."; else echo "Auto backup was not running."; fi
}

status_auto() {
  wings_check; echo "$WCHECK_MSG"
  if auto_alive; then echo "Auto backup: RUNNING ✅"; else echo "Auto backup: NOT running ❌"; fi
  local n; n="$(state_get NEXT)"
  echo "Backup interval: every $(iv_txt)"
  [[ "$n" =~ ^[0-9]+$ ]] && echo "Next backup: $(date -d "@$n" '+%F %T')  |  Successful backups so far: $(state_get COUNT | grep . || echo 0)"
  echo "--- last log ---"; tail -n 15 "$LOG_FILE"
}

# ---------------- RESTORE ----------------
# Gofile download: github.com/ltsdw/gofile-downloader (one pinned commit), in its own venv
GF_DIR="/opt/wings-backup"
GF_COMMIT="48349ba3d017d4531bc3bc3d150e365bdd98f0d6"
setup_downloader() {
  mkdir -p "$GF_DIR"
  if ! "$GF_DIR/venv/bin/python" -c 'import requests' 2>/dev/null; then
    echo "Setting up the downloader (first time only)..."
    if ! run_spin "Creating Python environment" python3 -m venv --clear "$GF_DIR/venv"; then
      run_spin "Installing python3-venv" bash -c 'apt-get update && apt-get install -y python3-venv'
      run_spin "Creating Python environment" python3 -m venv --clear "$GF_DIR/venv" || return 1
    fi
    run_spin "Installing downloader libraries" "$GF_DIR/venv/bin/pip" install -q requests || return 1
  fi
  if [[ ! -s "$GF_DIR/gofile-downloader.py" ]]; then
    curl -fsSL -o "$GF_DIR/gofile-downloader.py" "https://raw.githubusercontent.com/ltsdw/gofile-downloader/$GF_COMMIT/gofile-downloader.py" \
      || { rm -f "$GF_DIR/gofile-downloader.py"; return 1; }
  fi
}

# Best effort: asks Gofile how big the shared files are (so the panel can show % and ETA). Prints bytes or 0.
gofile_total_size() {
  local code="$1" tok="$GOFILE_TOKEN" r
  if [[ -z "$tok" ]]; then
    tok="$(curl -sS --max-time 15 -X POST https://api.gofile.io/accounts 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["token"])' 2>/dev/null)"
  fi
  [[ -n "$tok" ]] || { echo 0; return 0; }
  r="$(curl -sS --max-time 20 -H "Authorization: Bearer $tok" "https://api.gofile.io/contents/$code?wt=4fd6sg89d7s6" 2>/dev/null \
    | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d.get("status")=="ok"; c=d["data"].get("children",{}); print(sum(int(v.get("size",0)) for v in c.values() if v.get("type")=="file"))' 2>/dev/null)"
  [[ "$r" =~ ^[0-9]+$ ]] && echo "$r" || echo 0
}

# $1 = gofile link, $2 = where to put the archive
gofile_download() {
  local code="${1%/}" dir found pid total rc
  code="${code##*/}"; dir="$(dirname "$2")/gofile"
  setup_downloader || { echo "Downloader setup failed (log: $LOG_FILE)"; return 1; }
  mkdir -p "$dir"
  total="$(gofile_total_size "$code")"
  GF_DOWNLOAD_DIR="$dir" "$GF_DIR/venv/bin/python" "$GF_DIR/gofile-downloader.py" "https://gofile.io/d/$code" >> "$LOG_FILE" 2>&1 < /dev/null 9>&- &
  pid=$!
  progress_monitor "$pid" "${total:-0}" "Downloading backup from Gofile" "dir:$dir"; rc=$?
  ((rc == 0)) || { echo "Downloader error. Last log lines:"; tail -n 6 "$LOG_FILE"; return 1; }
  found="$(find "$dir/$code" -type f \( -name '*.tar.zst' -o -name '*.tar.gz' \) -printf '%f\t%p\n' 2>/dev/null | sort | tail -1 | cut -f2)"
  [[ -n "$found" ]] || return 1
  mv -f "$found" "$2"; rm -rf "$dir"
}

# Before restoring, shows what currently exists at each Wings location
show_targets() {
  local data p
  data="$(tar -xOf "$1" etc/pterodactyl/config.yml 2>/dev/null | awk '/^[[:space:]]*data:/{print $2; exit}')"
  echo "Wings will be restored to these places:"
  for p in /etc/pterodactyl /usr/local/bin/wings /etc/systemd/system/wings.service "${data:-/var/lib/pterodactyl/volumes}"; do
    if [[ -e "$p" ]]; then echo "  $p  -> exists (will be overwritten)"; else echo "  $p  -> does not exist (will be created)"; fi
  done
}

valid_archive() { [[ -s "$1" ]] && [[ "$(stat -c%s "$1")" -gt 1024 ]] && tar -tf "$1" >/dev/null 2>&1; }

install_docker() { run_spin "Installing Docker" bash -c 'curl -fsSL https://get.docker.com | sh'; }

# ---------------- VPS TYPE (KVM / LXC / OpenVZ / Docker ...) + DOCKER CHECK ----------------
# Sets VIRT (kvm, lxc, openvz, docker, none ...) and VIRT_KIND (full | container | unknown)
detect_virt() {
  VIRT="$(systemd-detect-virt 2>/dev/null)"
  if [[ -z "$VIRT" || "$VIRT" == none ]]; then
    if [[ -f /.dockerenv ]]; then VIRT=docker
    elif grep -qaE 'container=lxc' /proc/1/environ 2>/dev/null; then VIRT=lxc
    elif [[ -d /proc/vz && ! -d /proc/bc ]]; then VIRT=openvz
    else VIRT="${VIRT:-none}"; fi
  fi
  case "$VIRT" in
    kvm|qemu|vmware|microsoft|xen|oracle|parallels|bochs|bhyve|amazon|google|zvm|acrn|none) VIRT_KIND=full ;;
    lxc|lxc-libvirt|openvz|docker|podman|systemd-nspawn|wsl|proot|rkt) VIRT_KIND=container ;;
    *) VIRT_KIND=unknown ;;
  esac
}

virt_report() {
  local arch wb
  detect_virt
  arch="$(uname -m)"; [[ "$arch" == "x86_64" ]] && wb=amd64 || wb=arm64
  echo "=========== VPS type ==========="
  echo "  Virtualization : $VIRT ($VIRT_KIND)"
  echo "  CPU / Wings    : $arch -> Wings build linux_$wb (picked automatically)"
  if have_systemd; then echo "  systemd        : yes (Wings runs as a service)"; else echo "  systemd        : no (Wings runs as a background process)"; fi
  case "$VIRT_KIND" in
    full)      echo "  ✅ Full virtual machine / server - Docker and Wings work normally." ;;
    container) echo "  ⚠️  Container-type VPS ($VIRT) - Docker only works if the provider allowed it (nesting / privileged mode)." ;;
    *)         echo "  ⚠️  Unknown VPS type - the tool will test whether Docker really works." ;;
  esac
}

docker_advice() {
  case "$VIRT" in
    lxc|lxc-libvirt) echo "  LXC container: ask your provider to enable container nesting (Proxmox: Options -> Features -> Nesting; LXD: security.nesting=true), or choose a KVM VPS." ;;
    openvz)          echo "  OpenVZ normally cannot run Docker, and Wings needs Docker. You need a KVM (full virtual machine) VPS." ;;
    docker|podman)   echo "  You are inside a Docker/Podman container. Wings needs a Docker engine: run this container with --privileged (Docker-in-Docker), or install Wings on a KVM VPS / the host itself." ;;
    *)               echo "  Check: journalctl -u docker -n 50  and that the kernel supports overlay + cgroups." ;;
  esac
}

docker_start() {
  if have_systemd; then systemctl enable --now docker >/dev/null 2>&1 || true
  elif ! pgrep -x dockerd >/dev/null 2>&1; then ( setsid nohup dockerd >> /var/log/dockerd.log 2>&1 < /dev/null & ); fi
}
docker_restart() {
  if have_systemd; then systemctl restart docker >/dev/null 2>&1 || true
  else pkill -x dockerd 2>/dev/null; sleep 2; docker_start; fi
}
# waits up to 30 s until the Docker engine really answers
docker_ready() {
  local i
  for i in $(seq 1 15); do docker info >/dev/null 2>&1 && return 0; sleep 2; done
  return 1
}
# container VPS: Docker often cannot use overlay2 -> try fuse-overlayfs (the old daemon.json is backed up)
docker_fix_container() {
  run_spin "Installing fuse-overlayfs" apt-get install -y fuse-overlayfs || return 1
  mkdir -p /etc/docker
  [[ -f /etc/docker/daemon.json ]] && cp -p /etc/docker/daemon.json "/etc/docker/daemon.json.bak-$(date +%s)"
  echo '{"storage-driver":"fuse-overlayfs"}' > /etc/docker/daemon.json
  docker_restart
}

# Makes sure Docker is installed AND really working (quiet when it already works)
docker_setup() {
  if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then return 0; fi
  virt_report
  if ! command -v docker >/dev/null 2>&1; then
    echo "Docker not found, installing..."
    install_docker || command -v docker >/dev/null 2>&1 || { echo "❌ Docker install failed (log: $LOG_FILE)"; docker_advice; return 1; }
  fi
  docker_start
  if docker_ready; then echo "✅ Docker is working."; return 0; fi
  if [[ "$VIRT_KIND" == "container" ]]; then
    echo "Docker did not start in this container VPS -> trying the container-friendly storage driver (fuse-overlayfs)..."
    if docker_fix_container && docker_ready; then echo "✅ Docker is working (fuse-overlayfs)."; return 0; fi
  fi
  echo "❌ Docker is not working on this VPS."
  docker_advice
  have_systemd && journalctl -u docker -n 8 --no-pager 2>/dev/null
  return 1
}

# Menu d: shows the VPS type and whether Docker works
vps_check() {
  virt_report
  echo ""
  if ! command -v docker >/dev/null 2>&1; then echo "  ℹ️  Docker is not installed yet (it is installed automatically by menu 10 or 4)."
  elif docker info >/dev/null 2>&1; then echo "  ✅ Docker is installed and working ($(docker --version 2>/dev/null | cut -d, -f1))."
  else echo "  ❌ Docker is installed but NOT working."; docker_advice; fi
}

restore_wings() {
  local src="$1" tmp="/root/wings-restore" f url tok res code alt ans port
  mkdir -p "$tmp"; f="$tmp/wings-backup.archive"; rm -f "$f"

  if [[ -f "$src" ]]; then
    cp -f "$src" "$f"
  elif [[ "$src" =~ ^https?:// && ! "$src" =~ gofile\.io/d/ ]]; then
    download_tracked "$src" "$f" || { echo "Download failed."; rm -f "$f"; return 1; }
  else
    step_bar 1 7 "Setting up download from the Gofile link"
    step_bar 2 7 "Downloading the latest backup"
    if ! gofile_download "$src" "$f"; then
      echo "Download from Gofile failed."
      read -r -p "Enter a direct .tar.zst/.tar.gz URL or a local file path (empty = cancel): " alt
      [[ -z "$alt" ]] && return 1
      if [[ -f "$alt" ]]; then cp -f "$alt" "$f"; else download_tracked "$alt" "$f" || { rm -f "$f"; return 1; }; fi
    fi
  fi

  command -v zstd >/dev/null 2>&1 || apt-get install -y zstd >/dev/null 2>&1 || true
  valid_archive "$f" || { echo "This is not a valid backup archive (an HTML page or an incomplete file)."; rm -f "$f"; return 1; }
  echo "Archive OK ($(du -h "$f" | awk '{print $1}'))."

  show_targets "$f"
  echo "This will overwrite the current Wings data on this VPS."
  read -r -p "Type 'yes' to continue: " ans
  [[ "$ans" == "yes" ]] || { echo "Cancelled."; rm -f "$f"; return 1; }

  exec 9>"$LOCK_FILE"; flock -n 9 || { echo "A backup is running, waiting for it to finish..."; flock 9; }
  step_bar 3 7 "Stopping Wings + saving a safety copy of the old config"
  systemctl stop wings >/dev/null 2>&1 || true
  [[ -d /etc/pterodactyl ]] && tar -czf "/root/wings-pre-restore-$(date +%s).tar.gz" /etc/pterodactyl 2>/dev/null

  step_bar 4 7 "Extracting the Wings files to their original places"
  local comp=(-I zstd) total xrc
  [[ "$(head -c2 "$f" | od -An -tx1 | tr -d ' ')" == "1f8b" ]] && comp=(-z)
  total="$(stat -c%s "$f")"
  exec 8<"$f"
  tar "${comp[@]}" -xpf - -C / <&8 9>&- &
  progress_monitor $! "$total" "Extracting Wings files" fd:8; xrc=$?
  exec 8<&-
  ((xrc == 0)) || { echo ""; echo "Extract failed."; flock -u 9; return 1; }
  rm -f "$f"; rmdir "$tmp" 2>/dev/null
  echo "Archive file deleted (Wings files are in place)."

  flock -u 9
  step_bar 5 7 "Docker check"
  docker_setup || return 1
  systemctl enable --now docker >/dev/null 2>&1 || true

  step_bar 6 7 "Checking Wings binary + service"
  ensure_wings_bin || return 1
  ensure_wings_unit
  chmod 600 /etc/pterodactyl/config.yml 2>/dev/null || true
  systemctl daemon-reload
  systemctl enable --now wings >/dev/null 2>&1

  step_bar 7 7 "Testing Wings"
  sleep 8
  port="$(grep -m1 -E '^[[:space:]]+port:' /etc/pterodactyl/config.yml 2>/dev/null | awk '{print $2}')"; port="${port:-8080}"
  if systemctl is-active --quiet wings; then
    echo "✅ Wings service is running."
    ss -ltn 2>/dev/null | grep -q ":$port " && echo "✅ Port $port is listening." || echo "⚠️ Port $port is not listening yet."
    discord_send "♻️ Wings restore complete on \`$HOST\` — Wings running ✅" >/dev/null
  else
    echo "❌ Wings did not start. Last logs:"; journalctl -u wings -n 20 --no-pager
    discord_send "♻️ Wings restore on \`$HOST\` finished, but Wings did not start ❌" >/dev/null
    return 1
  fi
  echo ""
  wings_check; echo "$WCHECK_MSG"
  if [[ -f "$src" ]]; then rm -f -- "$src" && echo "The archive you gave was also deleted: $src"; fi
  echo "Restore + setup done."
  big_tick "Restore + setup done"
  echo "(If this is a new VPS/IP, update the node address in the Panel.)"
  echo ""
  read -r -p "Start auto backup now? (yes/no): " ans
  case "${ans,,}" in
    y|yes) ensure_credentials && { ask_interval || true; start_auto; } ;;
    *) echo "OK, auto backup not started. Later: wingsbackup auto" ;;
  esac
}

# ---------------- WINGS UP / CERTIFICATE / LOCAL ----------------
ensure_wings_bin() {
  [[ -x /usr/local/bin/wings ]] && return 0
  local arch; [[ "$(uname -m)" == "x86_64" ]] && arch="amd64" || arch="arm64"
  echo "Wings binary not found, downloading..."
  download_tracked "https://github.com/pterodactyl/wings/releases/latest/download/wings_linux_$arch" /usr/local/bin/wings || { echo "Wings download failed"; rm -f /usr/local/bin/wings; return 1; }
  chmod u+x /usr/local/bin/wings
}

ensure_wings_unit() {
  have_systemd || return 0
  [[ -f /etc/systemd/system/wings.service ]] && return 0
  cat > /etc/systemd/system/wings.service <<'WEOF'
[Unit]
Description=Pterodactyl Wings Daemon
After=docker.service
Requires=docker.service
PartOf=docker.service

[Service]
User=root
WorkingDirectory=/etc/pterodactyl
LimitNOFILE=4096000
PIDFile=/var/run/wings/daemon.pid
ExecStart=/usr/local/bin/wings
Restart=always
StartLimitInterval=180
StartLimitBurst=30
RestartSec=5s

[Install]
WantedBy=multi-user.target
WEOF
}

# Reads values from config.yml: api port / ssl enabled|cert|key / remote
cfg_api_port() { awk '/^api:/{f=1;next} f&&/^[^[:space:]#]/{f=0} f&&/^[[:space:]]+port:/{print $2; exit}' /etc/pterodactyl/config.yml 2>/dev/null | tr -d "\"'\r"; }
cfg_remote()   { awk '/^remote:/{print $2; exit}' /etc/pterodactyl/config.yml 2>/dev/null | tr -d "\"'\r"; }
cfg_ssl() {   # prints: enabled cert key  ("-" = not found)
  awk '/^[[:space:]]*ssl:/{f=1;next}
       f&&/^[[:space:]]*enabled:/&&!e{e=$2}
       f&&/^[[:space:]]*cert:/&&!c{c=$2}
       f&&/^[[:space:]]*key:/&&!k{k=$2}
       END{print (e?e:"-"), (c?c:"-"), (k?k:"-")}' /etc/pterodactyl/config.yml 2>/dev/null | tr -d "\"'\r"
}

# Bring Wings UP + show live logs below (Ctrl+C = only stops the logs, Wings keeps running)
wings_up() {
  local cfg=/etc/pterodactyl/config.yml port en cert key scheme code i
  [[ -f "$cfg" ]] || { echo "❌ $cfg does not exist. Use menu 6 (Local Wings) or 2 (restore) first."; return 1; }
  grep -qE '^[[:space:]]*token:' "$cfg" || { echo "❌ config.yml has no token (empty/incomplete). Use menu 6 to paste the config from the Panel."; return 1; }
  ensure_wings_bin || return 1
  docker_setup || { echo "❌ Docker is not usable on this VPS - Wings cannot run game servers without it (menu 13 shows the details)."; return 1; }
  if have_systemd; then
    systemctl enable --now docker >/dev/null 2>&1 || true
    ensure_wings_unit
    chmod 600 "$cfg" 2>/dev/null || true
    systemctl daemon-reload
    systemctl enable wings >/dev/null 2>&1
    echo "Starting Wings (systemd)..."
    systemctl restart wings
  else
    pkill -x wings 2>/dev/null; sleep 1
    echo "Starting Wings (background process)..."
    ( cd /etc/pterodactyl && setsid nohup /usr/local/bin/wings >> /var/log/wings-run.log 2>&1 < /dev/null & )
  fi

  port="$(cfg_api_port)"; port="${port:-8080}"
  read -r en cert key <<< "$(cfg_ssl)"
  scheme=http; [[ "$en" == "true" ]] && scheme=https
  code=000
  for i in 1 2 3 4 5 6 7 8 9 10; do
    sleep 2
    code="$(curl -sk --max-time 4 -o /dev/null -w '%{http_code}' "$scheme://127.0.0.1:$port/api/system" 2>/dev/null)"
    [[ "$code" != "000" ]] && break
  done
  echo ""
  if [[ "$code" != "000" ]]; then
    echo "✅ Wings is UP - API port $port is answering ($scheme, HTTP $code; 401 is normal, the token comes from the Panel)."
    big_tick "Wings is UP - API port $port is answering"
    echo "   In the Panel the node heart (heartbeat) should turn green, this can take 1-2 minutes."
  else
    big_cross "Wings is not answering"; echo "❌ Wings is not answering on port $port. Creating a problem report..."
    issue_report
  fi
  echo ""
  echo "---- Wings live logs (Ctrl+C = stop watching logs, Wings keeps running) ----"
  trap 'true' INT
  if have_systemd; then journalctl -u wings -n 40 -f --no-pager; else tail -n 40 -f /var/log/wings-run.log; fi
  trap - INT
  echo ""; echo "Stopped watching logs. Wings keeps running in the background."
  [[ "$code" != "000" ]]
}

# Verify the Wings certificate (and the TLS link to the Panel)
cert_check() {
  local cfg=/etc/pterodactyl/config.yml en cert key port remote a b out rc live want
  [[ -f "$cfg" ]] || { echo "❌ $cfg not found."; return 1; }
  command -v openssl >/dev/null 2>&1 || apt-get install -y openssl >/dev/null 2>&1
  read -r en cert key <<< "$(cfg_ssl)"
  port="$(cfg_api_port)"; port="${port:-8080}"; remote="$(cfg_remote)"
  echo "=========== Wings Certificate Check ==========="
  echo "Config: api port=$port | ssl enabled=$en"
  if [[ "$en" != "true" ]]; then
    echo "ℹ️  Wings SSL is OFF (api.ssl.enabled: false) -> no certificate is connected (fine for local/http)."
  else
    echo "cert: $cert"; echo "key : $key"
    if [[ ! -r "$cert" ]]; then echo "❌ Certificate file is missing or unreadable: $cert"
    elif [[ ! -r "$key" ]]; then echo "❌ Key file is missing or unreadable: $key"
    else
      echo "✅ Certificate and key files found."
      openssl x509 -in "$cert" -noout -subject -issuer -startdate -enddate 2>/dev/null | sed 's/^/   /'
      openssl x509 -in "$cert" -noout -ext subjectAltName 2>/dev/null | sed 's/^/   /'
      if openssl x509 -in "$cert" -noout -checkend 0 >/dev/null 2>&1; then
        if openssl x509 -in "$cert" -noout -checkend 604800 >/dev/null 2>&1; then echo "✅ Certificate is valid (more than 7 days left)."
        else echo "⚠️  Certificate expires within 7 days - renew it (menu 11)."; fi
      else echo "❌ Certificate has EXPIRED - get a new one (menu 11)."; fi
      a="$(openssl x509 -in "$cert" -noout -pubkey 2>/dev/null | openssl md5 2>/dev/null)"
      b="$(openssl pkey -in "$key" -pubout 2>/dev/null | openssl md5 2>/dev/null)"
      if [[ -n "$a" && "$a" == "$b" ]]; then echo "✅ Key matches the certificate."
      else echo "❌ Key does NOT match the certificate (or the key could not be read)."; fi
    fi
    live="$(echo | timeout 8 openssl s_client -connect "127.0.0.1:$port" 2>/dev/null | openssl x509 -noout -fingerprint -sha256 2>/dev/null)"
    want="$(openssl x509 -in "$cert" -noout -fingerprint -sha256 2>/dev/null)"
    if [[ -z "$live" ]]; then echo "ℹ️  No TLS answer on port $port right now (Wings may be stopped)."
    elif [[ "$live" == "$want" ]]; then echo "✅ Wings is live on port $port and serving THIS certificate."
    else echo "❌ Wings on port $port is serving a DIFFERENT certificate (restart Wings: menu 4)."; fi
  fi
  if [[ "$remote" == https://* ]]; then
    out="$(curl -sS --max-time 10 -o /dev/null -w '%{http_code}' "$remote" 2>&1)"; rc=$?
    if ((rc == 0)); then echo "✅ Wings can verify the Panel's SSL certificate ($remote, HTTP $out)."
    else echo "❌ TLS verification of the Panel ($remote) failed: ${out:0:200}"; fi
  elif [[ -n "$remote" ]]; then
    echo "ℹ️  Panel remote is plain http ($remote) -> no TLS verification needed."
  fi
  echo "================================================"
}

# ---------------- CERTIFICATE MANAGER (status / remove / connect new / verify) ----------------
CERT_DIR="/etc/pterodactyl/certs"
ISSUE_FILE="/root/wings-issue-report.txt"

# Short info about one certificate file: name, SAN (IP/domain), expiry
cert_info() {
  local f="$1" subj san end
  subj="$(openssl x509 -in "$f" -noout -subject 2>/dev/null | sed 's/^subject= *//')"
  san="$(openssl x509 -in "$f" -noout -ext subjectAltName 2>/dev/null | tail -n +2 | sed 's/^ *//' | tr '\n' ' ')"
  end="$(openssl x509 -in "$f" -noout -enddate 2>/dev/null | cut -d= -f2)"
  echo "     Name           : ${subj:--}"
  echo "     IP/Domain (SAN): ${san:--}"
  echo "     Expires        : ${end:--}"
}

# Reads what Wings config.yml points to -> CERT_EN, CERT_PATH, CERT_KEY ("" = nothing set)
cert_state() {
  local en c k
  CERT_EN="-"; CERT_PATH=""; CERT_KEY=""
  [[ -f /etc/pterodactyl/config.yml ]] || return 1
  read -r en c k <<< "$(cfg_ssl)"
  CERT_EN="$en"; [[ "$c" != "-" ]] && CERT_PATH="$c"; [[ "$k" != "-" ]] && CERT_KEY="$k"
  return 0
}
# true only if config points to a certificate file that really exists
cert_connected() { cert_state; [[ -n "$CERT_PATH" && -e "$CERT_PATH" ]]; }

# Changes enabled/cert/key in the api.ssl block of config.yml. $1=enabled $2=cert $3=key
cfg_set_ssl() {
  local cfg=/etc/pterodactyl/config.yml tmp; tmp="$(mktemp)"
  awk -v en="$1" -v c="$2" -v k="$3" '
    /^[[:space:]]*ssl:[[:space:]]*$/ { f=1; hit=1; match($0,/^[[:space:]]*/); ind=RLENGTH; print; next }
    f && $0 !~ /^[[:space:]]*$/ { match($0,/^[[:space:]]*/); if (RLENGTH<=ind) f=0 }
    f && /^[[:space:]]*enabled:/ { sub(/enabled:.*/,"enabled: " en); print; next }
    f && /^[[:space:]]*cert:/    { sub(/cert:.*/,"cert: " c); print; next }
    f && /^[[:space:]]*key:/     { sub(/key:.*/,"key: " k); print; next }
    { print }
    END { exit hit ? 0 : 1 }' "$cfg" > "$tmp" || { rm -f "$tmp"; return 1; }
  cat "$tmp" > "$cfg"; rm -f "$tmp"; chmod 600 "$cfg"
}

# Permanently deletes given cert/key files (+ any *.pem/*.crt/*.key left in CERT_DIR)
cert_wipe() {
  local f
  for f in "$@"; do
    [[ -n "$f" && "$f" != "/" ]] || continue
    case "$f" in /etc/letsencrypt/*) continue ;; esac     # never delete Let's Encrypt files (certbot owns them)
    if [[ -L "$f" ]]; then rm -f -- "$f"; else shred -u -- "$f" 2>/dev/null || rm -f -- "$f"; fi
  done
  if [[ -d "$CERT_DIR" ]]; then
    find "$CERT_DIR" -maxdepth 1 -type f \( -name '*.pem' -o -name '*.crt' -o -name '*.key' \) -exec shred -u {} + 2>/dev/null
    find "$CERT_DIR" -maxdepth 1 \( -type f -o -type l \) \( -name '*.pem' -o -name '*.crt' -o -name '*.key' \) -delete 2>/dev/null
  fi
}

# Remove the connected certificate for good, then DETECT that it is really gone
cert_remove() {
  local cfg=/etc/pterodactyl/config.yml ans bak oc ok try left port i code
  cert_state; oc="$CERT_PATH"; ok="$CERT_KEY"
  bak="/root/wings-cert-old-$(date +%s)"
  echo ""
  echo "This will REMOVE the certificate connected to Wings:"
  echo "  - delete file: $oc"
  [[ -n "$ok" ]] && echo "  - delete file: $ok"
  echo "  - any other .pem/.crt/.key files inside $CERT_DIR are deleted too"
  echo "  - Wings config: api.ssl.enabled -> false (a copy of config.yml is saved first)"
  echo "  (Let's Encrypt files in /etc/letsencrypt are never deleted, only disconnected from Wings)"
  read -r -p "Type 'yes' to continue: " ans
  [[ "$ans" == "yes" ]] || { echo "Cancelled. Nothing was deleted."; return 1; }
  mkdir -p "$bak"; chmod 700 "$bak"; cp -p "$cfg" "$bak/config.yml"
  echo "Config copy saved: $bak/config.yml"
  echo "Deleting certificate files..."
  for try in 1 2 3; do
    cert_wipe "$oc" "$ok"; left=0
    case "$oc" in /etc/letsencrypt/*) ;; *) [[ -e "$oc" || -L "$oc" ]] && left=1 ;; esac
    case "$ok" in /etc/letsencrypt/*) ;; *) [[ -n "$ok" && ( -e "$ok" || -L "$ok" ) ]] && left=1 ;; esac
    ((left == 0)) && break
    echo "Check: files are still there (try $try/3) -> deleting again..."
  done
  echo "Verifying that it is really gone..."
  if ((left)); then
    echo "❌ Could not delete the files (permissions or immutable flag? try: chattr -i). config.yml was NOT changed - fix it and try again."
    return 1
  fi
  echo "✅ Removed/disconnected: $oc"; [[ -n "$ok" ]] && echo "✅ Removed/disconnected: $ok"
  if cfg_set_ssl false "" ""; then
    cert_state
    if [[ -z "$CERT_PATH" ]]; then echo "✅ Wings config: no certificate connected."
    else echo "❌ config.yml still points to a certificate: $CERT_PATH"; return 1; fi
  else
    echo "⚠️  Could not edit the api.ssl block in config.yml (check it manually)."
  fi
  if { have_systemd && systemctl is-active --quiet wings 2>/dev/null; } || pgrep -x wings >/dev/null 2>&1; then
    echo "Restarting Wings so the old certificate is no longer served..."
    wings_restart_quiet >/dev/null 2>&1
    port="$(cfg_api_port)"; port="${port:-8080}"; code=000
    for i in 1 2 3 4 5 6 7 8 9 10; do
      sleep 2
      code="$(curl -sk --max-time 4 -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/api/system" 2>/dev/null)"
      [[ "$code" != "000" ]] && break
    done
    if [[ -n "$(echo | timeout 8 openssl s_client -connect "127.0.0.1:$port" 2>/dev/null | openssl x509 -noout -fingerprint 2>/dev/null)" ]]; then
      echo "❌ Wings on port $port is STILL serving a certificate."; return 1
    fi
    if [[ "$code" == "000" ]]; then echo "⚠️  Wings did not answer after restart (check menu 4 / wingsbackup report)."
    else echo "✅ Wings port $port is no longer serving a certificate."; fi
  else
    echo "ℹ️  Wings is not running, nothing to restart."
  fi
  echo "✅ Certificate removed. Going back..."
  return 0
}

# Restart Wings without tailing logs
wings_restart_quiet() {
  ensure_wings_bin || return 1
  if have_systemd; then
    ensure_wings_unit; systemctl daemon-reload; systemctl restart wings
  else
    pkill -x wings 2>/dev/null; sleep 1
    ( cd /etc/pterodactyl && setsid nohup /usr/local/bin/wings >> /var/log/wings-run.log 2>&1 < /dev/null & )
  fi
}

# Proves the link: the certificate Wings serves on its port == the certificate file in config
cert_link_test() {
  local port want got i
  cert_state; port="$(cfg_api_port)"; port="${port:-8080}"
  want="$(openssl x509 -in "$CERT_PATH" -noout -fingerprint -sha256 2>/dev/null)"
  for i in 1 2 3 4 5 6 7 8 9 10; do
    sleep 2
    got="$(echo | timeout 8 openssl s_client -connect "127.0.0.1:$port" 2>/dev/null | openssl x509 -noout -fingerprint -sha256 2>/dev/null)"
    [[ -n "$got" ]] && break
  done
  if [[ -z "$got" ]]; then echo "❌ Wings is not answering TLS on port $port (check: wingsbackup report)."; return 1; fi
  if [[ "$got" == "$want" ]]; then echo "✅ LINKED: Wings on this VPS is serving the new certificate (port $port)."; return 0; fi
  echo "❌ Wings is serving a DIFFERENT certificate on port $port."; return 1
}

# Connect a new certificate (only when none is connected)
cert_connect() {
  local cfg=/etc/pterodactyl/config.yml m host days san a b ans tc tk newc newk
  [[ -f "$cfg" ]] || { echo "❌ $cfg not found. Use menu 6 (Local Wings) or 2 (restore) first."; return 1; }
  command -v openssl >/dev/null 2>&1 || apt-get install -y openssl >/dev/null 2>&1
  if cert_connected; then echo "A certificate is still connected. Remove it first."; return 1; fi
  newc="$CERT_DIR/fullchain.pem"; newk="$CERT_DIR/privkey.pem"
  echo ""
  echo "How do you want to connect a new certificate?"
  echo "  1) Create a new self-signed certificate (enter IP or domain)"
  echo "  2) Paste my own certificate + key (nano)"
  echo "  3) Get a real Let's Encrypt certificate for my domain (automatic)"
  echo "  0) Cancel"
  read -r -p "Choose a number: " m || return 1
  if [[ "$m" == "3" ]]; then cert_auto; return $?; fi
  [[ "$m" == "1" || "$m" == "2" ]] || { echo "Cancelled. Nothing changed."; return 1; }
  mkdir -p "$CERT_DIR"; chmod 700 "$CERT_DIR"
  tc="$CERT_DIR/.new-cert.pem"; tk="$CERT_DIR/.new-key.pem"; rm -f "$tc" "$tk"
  if [[ "$m" == "1" ]]; then
    read -r -p "IP or domain Wings will run on (e.g. 1.2.3.4 or node.example.com): " host || return 1
    host="${host//[[:space:]]/}"; [[ -n "$host" ]] || { echo "Empty, cancelled."; return 1; }
    if [[ "$host" =~ ^[0-9.]+$ || "$host" == *:* ]]; then san="IP:$host"; else san="DNS:$host"; fi
    read -r -p "Valid for how many days? (Enter = 365): " days || return 1
    if [[ ! "$days" =~ ^[0-9]+$ ]] || ((days < 1)); then days=365; fi
    openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days "$days" -keyout "$tk" -out "$tc" \
      -subj "/CN=$host" -addext "subjectAltName=$san" >/dev/null 2>&1 \
      || { echo "❌ Could not create the certificate. Nothing changed."; rm -f "$tc" "$tk"; return 1; }
  else
    command -v nano >/dev/null 2>&1 || apt-get install -y nano >/dev/null 2>&1
    : > "$tc"; : > "$tk"
    echo "First paste the CERTIFICATE (fullchain, -----BEGIN CERTIFICATE-----)."
    echo "Save: Ctrl+O, Enter  |  Exit: Ctrl+X.  Then nano opens again for the KEY."
    sleep 2; nano "$tc"
    echo "Now paste the KEY (-----BEGIN PRIVATE KEY-----)."
    sleep 1; nano "$tk"
  fi
  if ! openssl x509 -in "$tc" -noout >/dev/null 2>&1; then
    echo "❌ This is not a valid certificate. Nothing changed."; rm -f "$tc" "$tk"; return 1
  fi
  a="$(openssl x509 -in "$tc" -noout -pubkey 2>/dev/null | openssl md5 2>/dev/null)"
  b="$(openssl pkey -in "$tk" -pubout 2>/dev/null | openssl md5 2>/dev/null)"
  if [[ -z "$a" || "$a" != "$b" ]]; then
    echo "❌ The key does not match this certificate. Nothing changed."; rm -f "$tc" "$tk"; return 1
  fi
  mv -f "$tc" "$newc"; mv -f "$tk" "$newk"; chmod 644 "$newc"; chmod 600 "$newk"
  if ! cfg_set_ssl true "$newc" "$newk"; then
    rm -f "$newc" "$newk"
    echo "❌ No api.ssl block found in config.yml, so the certificate could not be connected."
    echo "   Use menu 6 to paste the full Panel config, then try again."; return 1
  fi
  if cert_connected && [[ "$CERT_EN" == "true" && "$CERT_PATH" == "$newc" && "$CERT_KEY" == "$newk" && -s "$newk" ]]; then
    echo ""; echo "✅ Checked: new certificate is connected to Wings:"; cert_info "$newc"
  else
    echo "❌ Check failed: config.yml does not point to the new certificate."; return 1
  fi
  echo "⚠️  In the Panel the node FQDN/IP must match this certificate and 'Communicate Over SSL' must be ON."
  echo "   A self-signed certificate is not trusted by browsers (use a domain + Let's Encrypt: menu 11)."
  read -r -p "Restart Wings now and test the connection? (yes/no): " ans
  case "${ans,,}" in
    y|yes) echo "Restarting Wings..."; wings_restart_quiet && cert_link_test ;;
    *) echo "OK. Restart Wings later (menu 4) so it loads the new certificate." ;;
  esac
}

# certbot is not installed (new VPS) -> installs it automatically: apt update + apt install certbot -y (output stays visible)
ensure_certbot() {
  local i
  command -v certbot >/dev/null 2>&1 && return 0
  echo "certbot not found -> installing (apt update + apt install certbot -y)..."
  export DEBIAN_FRONTEND=noninteractive
  for i in $(seq 1 30); do fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1 || break; sleep 2; done
  apt-get update
  apt-get install certbot openssl curl -y || {
    echo "apt failed -> repairing and trying again..."
    dpkg --configure -a; apt-get -f install -y; apt-get update
    apt-get install certbot openssl curl -y
  }
  command -v certbot >/dev/null 2>&1
}

# Asks for a value, shows it back and asks "are you sure?". "no" = the value is removed and asked again.
# $1 = question, $2 = name (domain/email), $3 = regex to validate. Result in ASK_VAL.
ask_confirmed() {
  local v a
  while true; do
    read -r -p "$1" v || return 1
    v="${v//[[:space:]]/}"
    if [[ -z "$v" ]]; then echo "The $2 cannot be empty."; continue; fi
    if [[ ! "$v" =~ $3 ]]; then echo "❌ \"$v\" does not look like a valid $2. Enter it again."; continue; fi
    echo ""
    echo "   Your $2: $v"
    read -r -p "Are you sure this $2 is correct? (yes = continue / no = remove it and enter again): " a || return 1
    case "${a,,}" in
      y|yes) ASK_VAL="$v"; return 0 ;;
      *) echo "Removed. Enter the $2 again."; echo "" ;;
    esac
  done
}

# Deletes a Let's Encrypt certificate completely (certbot delete). If Wings uses it, it is disconnected first.
cert_le_delete() {
  local names=() n ans pick i=1
  command -v certbot >/dev/null 2>&1 || { echo "certbot is not installed - no Let's Encrypt certificates here."; return 1; }
  mapfile -t names < <(ls -1 /etc/letsencrypt/live 2>/dev/null | grep -v '^README$')
  ((${#names[@]} > 0)) || { echo "No Let's Encrypt certificates found."; return 1; }
  echo "Let's Encrypt certificates on this VPS:"
  for n in "${names[@]}"; do echo "  $i) $n"; i=$((i + 1)); done
  read -r -p "Number to delete (0 = cancel): " pick || return 1
  if [[ ! "$pick" =~ ^[0-9]+$ ]] || ((pick < 1 || pick > ${#names[@]})); then echo "Cancelled."; return 1; fi
  n="${names[pick-1]}"
  read -r -p "Type 'yes' to permanently delete the certificate '$n': " ans
  [[ "$ans" == "yes" ]] || { echo "Cancelled. Nothing was deleted."; return 1; }
  cert_state
  if [[ "$CERT_PATH" == "/etc/letsencrypt/live/$n/"* ]]; then
    cp -p /etc/pterodactyl/config.yml "/root/wings-config-before-cert-delete-$(date +%s).yml"
    cfg_set_ssl false "" "" && echo "✅ Disconnected from the Wings config (api.ssl.enabled: false)."
  fi
  if certbot delete --cert-name "$n" --non-interactive; then flash_ok "Certificate '$n' deleted."
  else echo "❌ certbot delete failed (see the output above)."; return 1; fi
  if [[ -f /etc/pterodactyl/config.yml ]] && { systemctl is-active --quiet wings 2>/dev/null || pgrep -x wings >/dev/null 2>&1; }; then
    echo "Restarting Wings..."; wings_restart_quiet >/dev/null 2>&1
  fi
}

# Cloudflare proxy ON: certificate is verified over DNS with a Cloudflare API token (no port 80 needed).
# Installs the certbot Cloudflare plugin, asks for the token (hidden), checks it with Cloudflare and saves it for auto-renew.
cf_token_setup() {
  local cred="$1" tok resp
  if ! dpkg -s python3-certbot-dns-cloudflare >/dev/null 2>&1; then
    echo "Installing the Cloudflare plugin for certbot..."
    apt-get install -y python3-certbot-dns-cloudflare || { apt-get update; apt-get install -y python3-certbot-dns-cloudflare; } \
      || { echo "❌ Could not install python3-certbot-dns-cloudflare."; return 1; }
  fi
  echo ""
  echo "Cloudflare API token needed (proxy ON -> the certificate is verified through DNS):"
  echo "  1) Cloudflare dashboard -> My Profile -> API Tokens -> Create Token"
  echo "  2) Use the template 'Edit zone DNS' (Zone > DNS > Edit) for your domain's zone"
  echo "  3) Copy the token and paste it here (it is hidden while you type)"
  while true; do
    read -r -s -p "Cloudflare API token (empty = cancel): " tok || return 1
    echo ""
    tok="${tok//[[:space:]]/}"
    [[ -n "$tok" ]] || { echo "Cancelled."; return 1; }
    if [[ ! "$tok" =~ ^[A-Za-z0-9_-]{20,100}$ ]]; then echo "❌ That does not look like a Cloudflare API token. Paste it again."; continue; fi
    resp="$(curl -sS --max-time 20 -H "Authorization: Bearer $tok" https://api.cloudflare.com/client/v4/user/tokens/verify 2>&1)"
    if printf '%s' "$resp" | grep -Eq '"status" *: *"active"'; then break; fi
    echo "❌ Cloudflare did not accept this token. Check it and paste it again."
  done
  mkdir -p "$(dirname "$cred")"; chmod 700 "$(dirname "$cred")"
  ( umask 077; printf 'dns_cloudflare_api_token = %s\n' "$tok" > "$cred" )
  chmod 600 "$cred"
  echo "✅ Token verified and saved in $cred (root only; needed for automatic renewal)."
}

# Let's Encrypt certificate for Wings:  certbot check/install -> domain (+confirm) -> Cloudflare proxy yes/no -> email (+confirm) -> certificate -> enabled in Wings
cert_auto() {
  local cfg=/etc/pterodactyl/config.yml domain email pubip dnsip ans s stopped="" rc lc lk linked=0 choice reuse=0
  local px mode=http cred=/root/.secrets/certbot/cloudflare.ini
  local dre='^([A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?\.)+[A-Za-z]{2,}$'
  local ere='^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'
  fire_line 44; glow_line "Auto Certificate (Let's Encrypt)"; fire_line 44
  ensure_certbot || { echo "❌ certbot could not be installed."; note_issue "certbot install failed"; return 1; }

  step_bar 1 3 "Domain"
  ask_confirmed "Which domain is this node on? (e.g. in.legacycloud.fun): " "domain" "$dre" || return 1
  domain="$ASK_VAL"
  lc="/etc/letsencrypt/live/$domain/fullchain.pem"; lk="/etc/letsencrypt/live/$domain/privkey.pem"

  if [[ -d "/etc/letsencrypt/live/$domain" ]]; then
    echo ""
    echo "A certificate for $domain already exists on this VPS."
    echo "  1) Use the existing one (only connect it to Wings)"
    echo "  2) Remove it and create a new one"
    echo "  0) Cancel"
    read -r -p "Choose a number: " choice || return 1
    case "$choice" in
      1) reuse=1 ;;
      2) certbot delete --cert-name "$domain" --non-interactive || { echo "❌ Could not remove the old certificate."; return 1; }
         echo "✅ Old certificate removed." ;;
      *) echo "Cancelled."; return 1 ;;
    esac
  fi

  if ((!reuse)); then
    echo ""
    read -r -p "Is the Cloudflare proxy (orange cloud) ON for $domain? (yes = ON / no = OFF or not using Cloudflare): " px || return 1
    case "${px,,}" in y|yes) mode=dns ;; *) mode=http ;; esac
    if [[ "$mode" == "dns" ]]; then
      echo "ℹ️  Proxy ON -> the certificate is verified through the Cloudflare DNS API (port 80 is not needed)."
    else
      pubip="$(curl -4 -s --max-time 8 ifconfig.me 2>/dev/null)"
      dnsip="$(getent ahostsv4 "$domain" 2>/dev/null | awk '{print $1; exit}')"
      echo "This VPS IP: ${pubip:-unknown}  |  $domain points to: ${dnsip:-nothing}"
      if [[ -n "$pubip" && "$pubip" != "$dnsip" ]]; then
        echo "⚠️  DNS does not match this VPS (wrong A record, or the Cloudflare proxy is really ON - then run this again and answer yes)."
        read -r -p "Continue anyway? (yes/no): " ans
        [[ "${ans,,}" == y* ]] || { note_issue "certificate skipped: DNS mismatch"; return 1; }
      fi
    fi

    echo ""
    step_bar 2 3 "Email"
    ask_confirmed "Email address for Let's Encrypt (renewal notices): " "email" "$ere" || return 1
    email="$ASK_VAL"

    if [[ "$mode" == "dns" ]]; then
      cf_token_setup "$cred" || { note_issue "Cloudflare token setup failed"; return 1; }
      echo ""
      step_bar 3 3 "Creating the certificate (Cloudflare DNS)"
      echo "Running: certbot certonly --dns-cloudflare -d $domain -m $email"
      certbot certonly --dns-cloudflare --dns-cloudflare-credentials "$cred" --dns-cloudflare-propagation-seconds 30 \
        -d "$domain" -m "$email" --agree-tos --no-eff-email --non-interactive
      rc=$?
    else
      if ss -tln 2>/dev/null | grep -q ':80 '; then
        echo "Port 80 is busy:"; ss -tlnp 2>/dev/null | grep ':80 '
        for s in nginx apache2 caddy; do
          if systemctl is-active --quiet "$s" 2>/dev/null; then systemctl stop "$s" && stopped="$stopped $s"; fi
        done
        [[ -n "$stopped" ]] && echo "Temporarily stopped:$stopped (they start again after the certificate)."
      fi
      command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q active && ufw allow 80/tcp >/dev/null 2>&1
      echo ""
      step_bar 3 3 "Creating the certificate"
      echo "Running: certbot certonly --standalone -d $domain -m $email"
      certbot certonly --standalone -d "$domain" -m "$email" --agree-tos --no-eff-email --non-interactive
      rc=$?
      for s in $stopped; do systemctl start "$s" 2>/dev/null; done
    fi
    if ((rc != 0)); then
      echo ""; big_cross "Certificate failed"
      if [[ "$mode" == "dns" ]]; then
        echo "❌ certbot failed (exit $rc). Common causes: the token has no 'Zone > DNS > Edit' permission for this domain's zone, or the domain is not in this Cloudflare account."
      else
        echo "❌ certbot failed (exit $rc). Common causes: DNS not pointing here, port 80 blocked (cloud firewall), Cloudflare proxy ON (run again and answer yes), rate limit."
      fi
      echo "   Full log: /var/log/letsencrypt/letsencrypt.log"
      note_issue "certificate failed for $domain"; return 1
    fi
  fi

  [[ -s "$lc" && -s "$lk" ]] || { echo "❌ Certificate files not found: $lc"; note_issue "certificate files missing"; return 1; }
  echo "✅ Certificate ready:"; echo "   $lc"; echo "   $lk"
  big_tick "Certificate ready"

  mkdir -p /etc/letsencrypt/renewal-hooks/deploy
  printf '#!/bin/bash\nsystemctl restart wings\n' > /etc/letsencrypt/renewal-hooks/deploy/wings.sh
  chmod +x /etc/letsencrypt/renewal-hooks/deploy/wings.sh

  if [[ -f "$cfg" ]]; then
    if cfg_set_ssl true "$lc" "$lk"; then linked=1; echo "✅ Certificate enabled in Wings config (api.ssl.enabled: true)."
    else echo "⚠️  config.yml has no api.ssl block. Paste the full Panel config (menu 6), then run this again."; note_issue "config.yml has no ssl block"; fi
  else
    echo "ℹ️  config.yml does not exist yet. The certificate is ready - paste the Panel config (menu 6), then run option 11 again to enable it."
  fi

  if run_spin "Testing auto-renew" certbot renew --dry-run; then echo "✅ Auto-renew works (Wings restarts after each renewal)."
  else echo "⚠️  Auto-renew dry-run failed, check: certbot renew --dry-run"; fi

  if ((linked)) && grep -qE '^[[:space:]]*token:' "$cfg"; then
    echo "Restarting Wings to load the certificate..."
    wings_restart_quiet && cert_link_test || note_issue "Wings did not serve the new certificate"
    echo "⚠️  In the Panel: node FQDN = $domain and 'Communicate Over SSL' = ON."
  fi
  return 0
}

cert_menu() {
  local c2
  while true; do
    echo ""
    echo "=========== Wings Certificate ==========="
    if cert_connected; then
      if [[ "$CERT_EN" == "true" ]]; then echo "STATUS: CONNECTED to Wings (SSL enabled)"
      else echo "STATUS: Certificate file exists but Wings SSL is OFF (api.ssl.enabled: $CERT_EN)"; fi
      echo "  Certificate: $CERT_PATH"; echo "  Key        : ${CERT_KEY:--}"
      cert_info "$CERT_PATH"
      echo "-----------------------------------------"
      echo "  1) Remove this certificate (disconnect + delete files)"
      echo "  2) Verify certificate (full check)"
      echo "  3) Get a new Let's Encrypt certificate (installs certbot, asks domain + email)"
      echo "  4) Delete a Let's Encrypt certificate completely (certbot delete)"
      echo "  0) Back"
      read -r -p "Choose a number: " c2 || return 0
      case "$c2" in
        1) cert_remove ;;
        2) cert_check ;;
        3) cert_auto ;;
        4) cert_le_delete ;;
        0) return 0 ;;
        *) echo "Wrong choice, choose 0-4." ;;
      esac
    else
      echo "STATUS: No connection - no certificate is connected to Wings."
      [[ -n "$CERT_PATH" ]] && echo "  (config.yml still points to a missing file: $CERT_PATH)"
      echo "-----------------------------------------"
      echo "  1) Connect new certificate (self-signed / paste / Let's Encrypt)"
      echo "  2) Get a Let's Encrypt certificate (installs certbot, asks domain + email)"
      echo "  3) Delete a Let's Encrypt certificate (certbot delete)"
      echo "  0) Back"
      read -r -p "Choose a number: " c2 || return 0
      case "$c2" in
        1) cert_connect ;;
        2) cert_auto ;;
        3) cert_le_delete ;;
        0) return 0 ;;
        *) echo "Wrong choice, choose 0-3." ;;
      esac
    fi
  done
}

# If Wings has a problem, collects all the information in one file (token hidden) - send this file to get help
issue_report() {
  local cfg=/etc/pterodactyl/config.yml en cert key port pl
  {
    echo "===== Wings issue report — $(date '+%F %T') — $HOST ====="
    echo "--- Basic ---"
    detect_virt; echo "VPS type: $VIRT ($VIRT_KIND) | arch: $(uname -m)"
    if [[ -x /usr/local/bin/wings ]]; then echo "Wings binary: $(/usr/local/bin/wings --version 2>&1 | head -1)"; else echo "Wings binary: NOT FOUND"; fi
    if command -v docker >/dev/null 2>&1; then echo "Docker: $(systemctl is-active docker 2>&1)"; else echo "Docker: NOT FOUND"; fi
    if have_systemd; then echo "Wings service: $(systemctl is-active wings 2>&1)"; else echo "Wings service: (no systemd)"; fi
    if [[ -f "$cfg" ]]; then
      read -r en cert key <<< "$(cfg_ssl)"; port="$(cfg_api_port)"; port="${port:-8080}"
      echo "config.yml: present | api port=$port | ssl enabled=$en | remote=$(cfg_remote)"
      if grep -qE '^[[:space:]]*token:' "$cfg"; then echo "token line: present"; else echo "token line: MISSING (config incomplete/empty)"; fi
      echo "cert=$cert | key=$key"
    else
      port=8080; echo "config.yml: MISSING ($cfg)"
    fi
    pl="$(ss -ltn 2>/dev/null | grep ":$port " | head -1)"; echo "Port $port listen: ${pl:-nothing is listening}"
    if [[ -f "$cfg" ]]; then echo ""; echo "--- Certificate check ---"; cert_check 2>&1; fi
    echo ""
    echo "--- Last Wings logs ---"
    if have_systemd; then journalctl -u wings -n 80 --no-pager 2>&1; else tail -n 80 /var/log/wings-run.log 2>&1; fi
    echo ""
    echo "--- Error lines ---"
    { if have_systemd; then journalctl -u wings -n 300 --no-pager 2>&1; else tail -n 300 /var/log/wings-run.log 2>&1; fi; } \
      | grep -iE 'error|fatal|panic|fail|denied' | tail -n 15
    echo "===== end of report ====="
  } 2>&1 | sed -E 's/(token[A-Za-z_]*:).*/\1 ***hidden***/I' | tee "$ISSUE_FILE"
  chmod 600 "$ISSUE_FILE" 2>/dev/null
  echo ""
  echo "📄 The full report is saved here: $ISSUE_FILE"
  echo "   (the token is hidden). Send its content to get help with the fix."
}

# Local Wings: delete the old config.yml -> create a new one and open it in nano
local_wings() {
  local cfg=/etc/pterodactyl/config.yml bak ans
  command -v nano >/dev/null 2>&1 || apt-get install -y nano >/dev/null 2>&1
  mkdir -p /etc/pterodactyl
  if [[ -f "$cfg" ]]; then
    echo "The old $cfg will be deleted and Wings will be stopped."
    read -r -p "Type 'yes' to continue: " ans
    [[ "$ans" == "yes" ]] || { echo "Cancelled."; return 1; }
    have_systemd && systemctl stop wings >/dev/null 2>&1
    pkill -x wings 2>/dev/null
    bak="/root/wings-config-old-$(date +%s).yml"
    cp -p "$cfg" "$bak" && echo "(Safety copy of the old config: $bak)"
    rm -f "$cfg"
  fi
  cat > "$cfg" <<'CFGEOF'
# ===== LOCAL WINGS CONFIG =====
# 1) Remove all these # lines and paste the config from the Panel here
#    (Panel -> Admin -> Nodes -> your node -> Configuration).
# 2) For local use: keep the Panel's local URL in remote and api ssl enabled: false.
# 3) Save: Ctrl+O, Enter  |  Exit: Ctrl+X
CFGEOF
  chmod 600 "$cfg"
  echo "Created a new empty config.yml, opening it in nano..."
  sleep 1
  nano "$cfg"
  echo ""
  echo "Config saved. Now press 4 (Wings UP) in the menu."
}

# ---------------- FULL AUTO SETUP / AUTO CERTIFICATE / FIREWALL ----------------
SETUP_ISSUES=""
note_issue() { SETUP_ISSUES="${SETUP_ISSUES}  - $1"$'\n'; }

# apt install with automatic fixing (dpkg lock wait, broken packages, update + retry) - shows the fire spinner
apt_fix_install() {
  local i
  export DEBIAN_FRONTEND=noninteractive
  for i in $(seq 1 30); do fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1 || break; sleep 2; done
  run_spin "Installing: $*" apt-get install -y "$@" && return 0
  echo "   apt failed -> trying to fix it automatically..."
  run_spin "Repairing packages" bash -c 'dpkg --configure -a; apt-get -f install -y'
  run_spin "Updating package lists" apt-get update
  run_spin "Installing again: $*" apt-get install -y "$@" && return 0
  echo "❌ apt install $* failed. Last log lines:"; tail -n 8 "$LOG_FILE"
  return 1
}

# Firewall: enable it automatically (no questions) and allow ALL ports 1-65535 TCP+UDP.
# The SSH port is always allowed first, so you can never lock yourself out.
firewall_open_all() {
  local sshp
  echo "=========== Firewall ==========="
  command -v ufw >/dev/null 2>&1 || apt_fix_install ufw || { note_issue "ufw could not be installed"; return 1; }
  sshp="$(ss -tlnp 2>/dev/null | awk '/sshd/{n=split($4,a,":"); print a[n]; exit}')"; sshp="${sshp:-22}"
  ufw allow "$sshp"/tcp >/dev/null 2>&1
  ufw default allow outgoing >/dev/null 2>&1
  ufw allow 1:65535/tcp >/dev/null 2>&1
  ufw allow 1:65535/udp >/dev/null 2>&1
  ufw --force enable >/dev/null 2>&1
  if ufw status 2>/dev/null | grep -q "Status: active"; then
    echo "✅ Firewall is ON and ports 1-65535 (TCP+UDP) are open. SSH port $sshp kept open."
    echo "   Note: with every port open, the firewall does not block anything."
  else
    echo "❌ Firewall could not be enabled."; note_issue "firewall not enabled"; return 1
  fi
}

# Everything in one go: packages -> docker -> wings -> config -> certificate -> firewall -> Wings UP
full_setup() {
  local cfg=/etc/pterodactyl/config.yml ans
  SETUP_ISSUES=""
  big_loading "Full auto setup"
  echo "=========== FULL AUTO SETUP ==========="
  step_bar 1 6 "Packages (apt, auto-fix on error)"
  run_spin "Updating package lists" apt-get update || {
    run_spin "Repairing packages" bash -c 'dpkg --configure -a; apt-get -f install -y'
    run_spin "Updating package lists" apt-get update; }
  apt_fix_install curl ca-certificates openssl certbot ufw tar zstd python3 nano || note_issue "some packages could not be installed"
  step_bar 2 6 "Docker"
  docker_setup || note_issue "Docker is not working on this VPS type ($VIRT) - see the advice above"
  step_bar 3 6 "Wings binary + service"
  ensure_wings_bin || note_issue "Wings binary download failed"
  ensure_wings_unit; systemctl daemon-reload 2>/dev/null
  [[ -x /usr/local/bin/wings ]] && echo "✅ Wings binary present."
  step_bar 4 6 "Wings config.yml"
  if [[ -f "$cfg" ]] && grep -qE '^[[:space:]]*token:' "$cfg"; then
    echo "config.yml found with a token."
    read -r -p "Delete it and paste a NEW one from the Panel? (yes/no, Enter = no): " ans
    [[ "${ans,,}" == y* ]] && local_wings
  else
    echo "No usable config.yml -> opening it so you can paste the Panel config."
    local_wings
  fi
  step_bar 5 6 "Certificate"
  read -r -p "Get a Let's Encrypt certificate now? (yes/no): " ans
  if [[ "${ans,,}" == y* ]]; then cert_auto; else echo "Skipped (menu 11 later)."; fi
  step_bar 6 6 "Firewall"
  firewall_open_all
  echo ""
  fire_line 44; glow_line "SETUP SUMMARY"; fire_line 44
  if [[ -n "$SETUP_ISSUES" ]]; then echo "⚠️  Problems found:"; printf '%s' "$SETUP_ISSUES"; else echo "✅ No problems found."; big_tick "Setup finished - no problems"; fi
  echo "Starting Wings and showing logs..."
  wings_up
}

# Change the backup time (minutes) - works while auto backup is running, no need to turn it OFF/ON
change_interval() {
  local m="${1:-}" old="$INTERVAL" now
  echo "=========== Change backup time ==========="
  echo "Current interval: $(iv_txt)"
  if [[ "$m" =~ ^[0-9]+$ ]] && ((m >= 1 && m <= 10080)); then set_interval "$m"; else ask_interval || return 1; fi
  if ((INTERVAL == old)); then echo "The interval did not change."; return 0; fi
  now=$(date +%s)
  if auto_alive; then
    if [[ "$(state_get RUNNING)" == "1" ]]; then
      state_set RESCHED 1
      echo "A backup is running right now - it is NOT interrupted."
      echo "The new interval ($(iv_txt)) starts counting when this backup finishes."
    else
      state_set NEXT $((now + INTERVAL))
      echo "✅ Next backup at $(date -d "@$((now + INTERVAL))" '+%F %T'), then every $(iv_txt). Auto backup keeps running."
    fi
  else
    echo "Auto backup is OFF - the new interval is saved and used when you turn it ON (menu 1)."
  fi
}

# ---------------- NETWORK TEST + AUTO BACKUP HEALTH TEST ----------------
# Fills the BPATHS array with the same paths a real backup would archive
build_paths() {
  local p; BPATHS=()
  wings_check >/dev/null 2>&1
  for p in $BACKUP_PATHS "$DATA_DIR"; do
    [[ -e "$p" ]] || continue
    case " ${BPATHS[*]:-} " in *" $p "*) continue ;; esac
    if [[ "$p" == "$DATA_DIR" && "$DATA_DIR" == /var/lib/pterodactyl/* ]]; then continue; fi
    BPATHS+=("$p")
  done
}

# Measures the internet speed of this VPS and tells how long one backup upload will take
net_test() {
  local tmp res pid dl=0 ul=0 gf gfok=0 bytes est secs ratio=80 s1 s2 s3 s4 s5 s6 s7 sug lastsz
  echo "=========== Network test ==========="
  echo "Checking Gofile..."
  gf="$(curl -sS --max-time 10 -o /dev/null -w '%{time_connect}' https://api.gofile.io/ 2>/dev/null)" && gfok=1
  if ((gfok)); then
    gf="$(awk -v t="$gf" 'BEGIN{printf "%d", t*1000}')"; echo "  ✅ Gofile is reachable (connect time ${gf} ms)"
  else echo "  ❌ Gofile is NOT reachable from this VPS - uploads will fail until this is fixed."; fi
  tmp="$(mktemp)"; res="$(mktemp)"
  curl -sS --max-time 120 -o "$tmp" -w '%{speed_download}' "https://speed.cloudflare.com/__down?bytes=25000000" > "$res" 2>/dev/null 9>&- &
  pid=$!
  progress_monitor "$pid" 25000000 "Download speed test (25 MB)" "file:$tmp"
  dl="$(cat "$res")"; dl="${dl%.*}"; [[ "$dl" =~ ^[0-9]+$ ]] || dl=0
  head -c 20000000 /dev/zero > "$tmp"
  curl -sS --max-time 180 -F "file=@$tmp" -o /dev/null -w '%{speed_upload}' "https://speed.cloudflare.com/__up" > "$res" 2>/dev/null 9>&- &
  pid=$!
  progress_monitor "$pid" 20000000 "Upload speed test (20 MB)" io
  ul="$(cat "$res")"; ul="${ul%.*}"; [[ "$ul" =~ ^[0-9]+$ ]] || ul=0
  rm -f "$tmp" "$res"
  hb s1 "$dl"; hb s2 "$ul"
  echo ""
  echo "  Download speed : $s1/s  (about $((dl * 8 / 1000000)) Mbit/s)"
  echo "  Upload speed   : $s2/s  (about $((ul * 8 / 1000000)) Mbit/s)   <- this decides how fast backups are uploaded"
  if ((ul == 0)); then
    echo "  ❌ The speed test could not finish (no internet, or the test server is blocked). Try again in a minute."; return 1
  fi
  build_paths
  if ((${#BPATHS[@]} == 0)); then echo "  ⚠️  No Wings files found, so the backup time cannot be estimated."; return 0; fi
  bytes="$(measure_size "${BPATHS[@]}")"
  est=$((bytes * ratio / 100)); secs=$((est / ul))
  hb s3 "$bytes"; hb s4 "$est"; ht s5 "$secs"
  echo ""
  echo "  Wings data to back up    : $s3"
  echo "  Archive size (estimated) : about $s4  (backups of game data usually shrink to ~80%)"
  echo "  Upload time (estimated)  : about $s5   (plus a few minutes to compress)"
  if ((secs + 300 > INTERVAL)); then
    sug=$(( (secs * 13 / 10 + 600 + 59) / 60 ))
    echo "  ⚠️  Your auto backup interval is $(iv_txt), but one backup needs about $s5 - backups would run back to back."
    echo "      Suggested interval: at least $sug minutes   ->   wingsbackup auto $sug"
  else
    echo "  ✅ Your interval ($(iv_txt)) is long enough for one backup to finish."
  fi
  lastsz="$(state_get LASTSIZE)"
  if [[ "$lastsz" =~ ^[0-9]+$ ]] && ((lastsz > 0 && dl > 0)); then
    hb s6 "$lastsz"; ht s7 $((lastsz / dl))
    echo "  📥 Downloading your last backup ($s6) for a restore would take about $s7 at this download speed."
  elif ((dl > 0)); then
    ht s7 $((est / dl)); echo "  📥 Downloading a backup for a restore would take about $s7 at this download speed."
  fi
}

# Downloads a backup from Gofile, tests the archive and shows what is inside. Nothing is restored.
verify_backup() {
  local link ans dir f code total avail t0 el size speed comp list rc files servers s1 s2 s3 s4 ok=1 summary
  echo "=========== Backup download + check test ==========="
  echo "This downloads a backup from Gofile and checks it. Nothing is restored - your live Wings data is NOT touched."
  link="$(state_get LASTLINK)"
  if [[ -n "$link" ]]; then
    read -r -p "Gofile link (Enter = your last backup: $link): " ans || return 1
    [[ -n "${ans//[[:space:]]/}" ]] && link="${ans//[[:space:]]/}"
  else
    read -r -p "Paste the Gofile link of a backup: " link || return 1
    link="${link//[[:space:]]/}"
  fi
  [[ -n "$link" ]] || { echo "No link, cancelled."; return 1; }
  dir="/root/wings-verify"; rm -rf "$dir"; mkdir -p "$dir"; f="$dir/backup.archive"
  command -v zstd >/dev/null 2>&1 || apt-get install -y zstd >/dev/null 2>&1 || true
  if [[ "$link" =~ gofile\.io/d/ ]]; then
    code="${link%/}"; code="${code##*/}"; total="$(gofile_total_size "$code")"
  else total=0; fi
  avail="$(df -B1 --output=avail /root 2>/dev/null | tail -1 | tr -d ' ')"; avail="${avail:-0}"
  if ((total > 0)); then
    hb s1 "$total"; hb s2 "$avail"
    echo "Backup size: $s1  |  free disk space: $s2"
    if ((avail < total + total / 10)); then echo "❌ Not enough free disk space to download this backup."; rm -rf "$dir"; return 1; fi
    read -r -p "Download it now? (yes/no): " ans || return 1
    [[ "${ans,,}" == y* ]] || { echo "Cancelled."; rm -rf "$dir"; return 1; }
  fi
  t0=$SECONDS
  if [[ "$link" =~ gofile\.io/d/ ]]; then gofile_download "$link" "$f"; else download_tracked "$link" "$f"; fi
  rc=$?
  if ((rc != 0)) || [[ ! -s "$f" ]]; then echo "❌ Download failed."; rm -rf "$dir"; return 1; fi
  el=$((SECONDS - t0)); ((el < 1)) && el=1
  size="$(stat -c%s "$f")"; speed=$((size / el))
  comp=(-I zstd); [[ "$(head -c2 "$f" | od -An -tx1 | tr -d ' ')" == "1f8b" ]] && comp=(-z)
  list="$dir/list.txt"
  exec 8<"$f"
  tar "${comp[@]}" -tf - <&8 > "$list" 2>> "$LOG_FILE" 9>&- &
  progress_monitor $! "$size" "Testing the archive (reading every file)" fd:8; rc=$?
  exec 8<&-
  echo ""
  hb s1 "$size"; ht s2 "$el"; hb s3 "$speed"
  echo "  📥 Downloaded $s1 in $s2 (average $s3/s)"
  if ((rc != 0)); then
    echo "  ❌ The archive is DAMAGED or incomplete - a restore from this backup would fail."
    ok=0; summary="❌ Backup check FAILED on \`$HOST\` - the archive is damaged or incomplete."
  else
    files="$(wc -l < "$list")"
    servers="$(awk -F/ '$4=="volumes" && $5!=""{s[$5]=1} END{n=0; for(k in s) n++; print n}' "$list")"
    echo "  ✅ Archive is complete and readable ($files files)"
    echo "  ✅ Server folders inside: $servers"
    if grep -qx 'etc/pterodactyl/config.yml' "$list"; then echo "  ✅ Wings config.yml is inside"; else echo "  ⚠️  Wings config.yml is NOT inside"; ok=0; fi
    if grep -qx 'usr/local/bin/wings' "$list"; then echo "  ✅ Wings binary is inside"; else echo "  ⚠️  Wings binary is NOT inside"; fi
    ht s4 "$el"
    echo "  ⏱️  A restore from this backup needs about $s4 for the download, plus the extract time."
    summary="🔍 Backup check OK on \`$HOST\` — $files files, $servers server folders. Downloaded $s1 in $s2 (avg $s3/s)."
    ((ok)) || summary="⚠️ Backup check on \`$HOST\`: archive readable, but config.yml is missing. Downloaded $s1 in $s2."
  fi
  discord_send "$summary" >/dev/null
  rm -rf "$dir"
  echo "  🗑️  The downloaded test file was deleted."
  ((ok))
}

BAD=0
chk() { case "$1" in ok) echo "  ✅ $2" ;; warn) echo "  ⚠️  $2" ;; *) echo "  ❌ $2"; BAD=$((BAD + 1)) ;; esac; }

# Checks that everything the auto backup needs is really working
health_test() {
  local nx last cnt now rc bytes need avail s1 s2 left probs
  BAD=0; now=$(date +%s)
  echo "=========== Auto backup health test ==========="
  if auto_alive; then chk ok "Auto backup is running in the background (every $(iv_txt))"
  else chk bad "Auto backup is NOT running - press 1 in the menu to turn it ON"; fi
  nx="$(state_get NEXT)"
  if ! auto_alive; then :
  elif [[ "$nx" =~ ^[0-9]+$ ]]; then
    left=$((nx - now))
    if ((left >= 0)); then ht s1 "$left"; chk ok "Next backup at $(date -d "@$nx" '+%F %T') (in $s1)"
    else chk warn "The timer time has passed - the next backup starts as soon as the running one ends"; fi
  else chk warn "No timer saved yet (it is created when auto backup is turned ON)"; fi
  last="$(state_get LAST)"; cnt="$(state_get COUNT)"
  if [[ "$last" =~ ^[0-9]+$ ]]; then ht s1 $((now - last)); chk ok "Last successful backup: $s1 ago (total successful: ${cnt:-0})"
  else chk warn "No successful backup yet"; fi
  if wings_check; then chk ok "Wings data found ($DATA_DIR)"; else chk bad "Wings data NOT found ($DATA_DIR)"; fi
  if [[ -n "$DISCORD_WEBHOOK_URL" ]]; then
    if webhook_probe "$DISCORD_WEBHOOK_URL"; then chk ok "Discord webhook works (a test message was sent to your channel)"
    else chk bad "Discord webhook FAILED (HTTP $WH_CODE) - fix it with w"; fi
  else chk bad "Discord webhook is not set - set it with w"; fi
  if [[ -n "$GOFILE_TOKEN" ]]; then
    gofile_probe "$GOFILE_TOKEN"; rc=$?
    if ((rc == 0)); then chk ok "Gofile API token is valid (account $GF_ID)"
    elif ((rc == 2)); then chk bad "Cannot reach Gofile from this VPS"
    else chk bad "Gofile rejected the API token - fix it with g"; fi
  else chk bad "Gofile API token is not set - set it with g"; fi
  build_paths
  if ((${#BPATHS[@]} > 0)); then
    bytes="$(measure_size "${BPATHS[@]}")"; need=$((bytes * 80 / 100))
    avail="$(df -B1 --output=avail "$BACKUP_DIR" 2>/dev/null | tail -1 | tr -d ' ')"; avail="${avail:-0}"
    hb s1 "$avail"; hb s2 "$need"
    if ((avail > need)); then chk ok "Free disk space for the archive: $s1 (needed about $s2)"
    else chk bad "Not enough free disk space for the archive: $s1 free, about $s2 needed"; fi
  fi
  if compgen -G "$BACKUP_DIR/*-wings-*.tar.*" >/dev/null; then chk warn "A leftover archive is in $BACKUP_DIR (from a failed upload; it is deleted before the next backup)"; fi
  probs="$(tail -n 300 "$LOG_FILE" 2>/dev/null | grep -iE 'failed|error' | tail -n 3)"
  if [[ -n "$probs" ]]; then chk warn "Recent problems in the log:"; echo "$probs" | sed 's/^/        /'; fi
  echo ""
  if ((BAD == 0)); then echo "  ✅ Everything needed for auto backup is working."
  else echo "  ❌ $BAD problem(s) found - fix the ❌ lines above."; fi
}

# ---------------- DASHBOARD (animated bars) ----------------
# Days left of the certificate Wings uses (prints nothing when there is none)
cert_days_left() {
  local end e
  cert_state 2>/dev/null || return 0
  [[ -n "$CERT_PATH" && -r "$CERT_PATH" ]] || return 0
  command -v openssl >/dev/null 2>&1 || return 0
  end="$(openssl x509 -in "$CERT_PATH" -noout -enddate 2>/dev/null | cut -d= -f2)"
  [[ -n "$end" ]] || return 0
  e="$(date -d "$end" +%s 2>/dev/null)" || return 0
  echo $(( (e - $(date +%s)) / 86400 ))
}

# One line of a bar: label, n filled cells of w, shown percent, extra text
_bar_line() {
  local label="$1" n="$2" w="$3" pct="$4" extra="$5" i k col
  printf '\r  \033[38;5;214m%-9s\033[0m ' "$label"
  for ((i = 0; i < w; i++)); do
    if ((i < n)); then
      k=$((i * 100 / w))
      if   ((k < 40)); then col=46
      elif ((k < 60)); then col=190
      elif ((k < 75)); then col=226
      elif ((k < 88)); then col=208
      else col=196; fi
      printf '\033[38;5;%sm█' "$col"
    else printf '\033[38;5;238m░'; fi
  done
  printf '\033[0m \033[1m%3d%%\033[0m  %s\033[K' "$pct" "$extra"
}
# anim_bar "Label" PERCENT "extra text": the bar fills up with a fire gradient
anim_bar() {
  local label="$1" pct="${2:-0}" extra="${3:-}" w=30 n filled shown
  [[ "$pct" =~ ^[0-9]+$ ]] || pct=0
  ((pct > 100)) && pct=100
  filled=$((pct * w / 100))
  if [[ ! -t 1 ]]; then printf '  %-9s %3d%%  %s\n' "$label" "$pct" "$extra"; return 0; fi
  for ((n = 0; n <= filled; n++)); do
    shown=$((n * 100 / w)); ((shown > pct)) && shown=$pct
    _bar_line "$label" "$n" "$w" "$shown" "$extra"
    sleep 0.025
  done
  _bar_line "$label" "$filled" "$w" "$pct" "$extra"; echo
}
# coloured status dot: _dot 1|0 "text"
_dot() {
  if [[ -t 1 ]]; then
    if (($1)); then printf '\033[1;32m●\033[0m %s' "$2"; else printf '\033[1;31m●\033[0m %s' "$2"; fi
  else printf '%s' "$2"; fi
}

# Live overview of the VPS and everything the tool looks after
dashboard() {
  local u n s i w q sq st t1 t2 id1 id2 dt cpu mu=0 mt=0 mp=0 dpct=0 dused=0 dtot=0 dsz dus run srv days nx cnt last now p am cd_txt svc_ok=0
  read -r _ u n s i w q sq st _ < /proc/stat; t1=$((u + n + s + i + w + q + sq + st)); id1=$((i + w))
  sleep 0.4
  read -r _ u n s i w q sq st _ < /proc/stat; t2=$((u + n + s + i + w + q + sq + st)); id2=$((i + w))
  dt=$((t2 - t1)); ((dt < 1)) && dt=1
  cpu=$(( (dt - (id2 - id1)) * 100 / dt )); ((cpu < 0)) && cpu=0
  read -r mu mt < <(free -m 2>/dev/null | awk '/^Mem:/{print $3, $2}')
  mu=${mu:-0}; mt=${mt:-0}; ((mt > 0)) && mp=$((mu * 100 / mt))
  p="$(awk '/^[[:space:]]*data:/{print $2; exit}' /etc/pterodactyl/config.yml 2>/dev/null | tr -d "\"'\r")"
  [[ -n "$p" && -d "$p" ]] || p="$DATA_DIR"; [[ -d "$p" ]] || p=/
  read -r dpct dused dtot < <(df -P "$p" 2>/dev/null | awk 'NR==2{gsub("%","",$5); print $5, $3, $2}')
  dpct=${dpct:-0}; dused=${dused:-0}; dtot=${dtot:-0}
  hb dus $((dused * 1024)); hb dsz $((dtot * 1024))
  echo ""
  fire_line
  echo "   Wings Dashboard  ($HOST)"
  echo "   $BRAND"
  fire_line
  echo ""
  anim_bar "CPU"  "$cpu"  "load $(cut -d' ' -f1 /proc/loadavg 2>/dev/null)"
  anim_bar "RAM"  "$mp"   "${mu} MB of ${mt} MB"
  anim_bar "Disk" "$dpct" "$dus of $dsz  ($p)"
  days="$(cert_days_left)"
  if [[ "$days" =~ ^-?[0-9]+$ ]]; then
    if ((days >= 0)); then anim_bar "SSL" $((days * 100 / 90)) "$days days left"; else anim_bar "SSL" 0 "EXPIRED $((-days)) days ago"; fi
  fi
  echo ""
  if have_systemd && systemctl is-active --quiet wings 2>/dev/null; then svc_ok=1; elif pgrep -x wings >/dev/null 2>&1; then svc_ok=1; fi
  if ((svc_ok)); then printf '  %-17s ' "Wings service"; _dot 1 "running"; echo
  else printf '  %-17s ' "Wings service"; _dot 0 "NOT running"; echo; fi
  run="-"; command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1 && run="$(docker ps -q 2>/dev/null | wc -l)"
  printf '  %-17s %s\n' "Docker running" "$run container(s)"
  srv="$(ls -1 "$p" 2>/dev/null | wc -l)"; printf '  %-17s %s\n' "Server folders" "$srv"
  cert_state 2>/dev/null
  if [[ -n "$days" ]]; then printf '  %-17s ' "Certificate"; if [[ "$CERT_EN" == "true" ]]; then _dot 1 "connected to Wings"; else _dot 0 "file exists, Wings SSL is OFF"; fi; echo
  else printf '  %-17s ' "Certificate"; _dot 0 "not connected"; echo; fi
  if auto_alive; then printf '  %-17s ' "Auto backup"; _dot 1 "ON (every $(iv_txt))"; echo
  else printf '  %-17s ' "Auto backup"; _dot 0 "OFF"; echo; fi
  nx="$(state_get NEXT)"; cnt="$(state_get COUNT)"; last="$(state_get LAST)"; now=$(date +%s)
  if auto_alive && [[ "$nx" =~ ^[0-9]+$ ]]; then printf '  %-17s %s\n' "Next backup" "$(date -d "@$nx" '+%F %T')"; fi
  if [[ "$last" =~ ^[0-9]+$ ]]; then ht am $((now - last)); printf '  %-17s %s ago  (successful so far: %s)\n' "Last backup" "$am" "${cnt:-0}"
  else printf '  %-17s %s\n' "Last backup" "none yet"; fi
  echo ""
}

# Countdown: live timer to the next backup (press any key to go back)
countdown_view() {
  local nx now rem iv n w=30 i k col bar run last cnt sz ago f=0 txt key
  local -a sp=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
  if ! auto_alive; then echo "Auto backup is OFF - turn it ON first (menu 1)."; return 1; fi
  if [[ ! -t 1 ]]; then nx="$(state_get NEXT)"; [[ "$nx" =~ ^[0-9]+$ ]] && echo "Next backup at: $(date -d "@$nx" '+%F %T')"; return 0; fi
  printf '\033[?25l'
  for ((i = 0; i < 7; i++)); do echo; done
  while :; do
    now=$(date +%s); nx="$(state_get NEXT)"; iv="$(state_get INTERVAL)"
    [[ "$iv" =~ ^[0-9]+$ ]] && ((iv > 0)) || iv=$INTERVAL
    ((iv < 1)) && iv=1
    run="$(state_get RUNNING)"; last="$(state_get LAST)"; cnt="$(state_get COUNT)"; sz="$(state_get LASTSIZE)"
    [[ "$nx" =~ ^[0-9]+$ ]] || nx=$now
    rem=$((nx - now)); ((rem < 0)) && rem=0
    n=$(( (iv - rem) * w / iv )); ((n < 0)) && n=0; ((n > w)) && n=$w
    bar=""
    for ((i = 0; i < w; i++)); do
      if ((i < n)); then
        k=$((i * 100 / w))
        if ((k < 40)); then col=46; elif ((k < 60)); then col=190; elif ((k < 75)); then col=226; elif ((k < 88)); then col=208; else col=196; fi
        bar+=$'\033[38;5;'"$col"$'m█'
      else bar+=$'\033[38;5;238m░'; fi
    done
    printf '\033[7A'
    printf '\r\033[K\n'
    printf '\r\033[K  \033[1;38;5;214mAuto backup\033[0m  (every %s)\n' "$(iv_txt)"
    printf '\r\033[K\n'
    if [[ "$run" == "1" ]]; then
      printf '\r\033[K  \033[1;38;5;214m%s\033[0m \033[1mA backup is running right now...\033[0m\n' "${sp[f % 10]}"
    elif ((rem == 0)); then
      printf '\r\033[K  \033[1;38;5;214m%s\033[0m \033[1mBackup is starting...\033[0m\n' "${sp[f % 10]}"
    else
      printf -v txt '%02d:%02d:%02d' $((rem / 3600)) $((rem % 3600 / 60)) $((rem % 60))
      printf '\r\033[K  Next backup in \033[1;38;5;226m%s\033[0m   (at %s)\n' "$txt" "$(date -d "@$nx" +%T)"
    fi
    printf '\r\033[K  %s\033[0m\n' "$bar"
    if [[ "$last" =~ ^[0-9]+$ ]]; then ht ago $((now - last)); hb sz "${sz:-0}"; printf '\r\033[K  \033[2mLast backup: #%s, %s, %s ago\033[0m\n' "${cnt:-0}" "$sz" "$ago"
    else printf '\r\033[K  \033[2mLast backup: none yet\033[0m\n'; fi
    printf '\r\033[K  \033[2mPress any key to go back\033[0m\n'
    f=$((f + 1))
    if read -rsn1 -t 0.5 key; then break; fi
  done
  printf '\033[?25h\n'
}

# One check of the animated checklist: spinner for a moment, then the result line
_hc() {
  local lab="$1" st="$2" det="$3" i mark col
  local -a sp=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴)
  if _anim_on; then for ((i = 0; i < 6; i++)); do printf '\r  \033[1;38;5;214m%s\033[0m %s\033[K' "${sp[i]}" "$lab"; sleep 0.05; done; fi
  case "$st" in
    ok)   mark='✔'; col=46;  HC_OK=$((HC_OK + 1)) ;;
    warn) mark='▲'; col=214; HC_WARN=$((HC_WARN + 1)) ;;
    *)    mark='✖'; col=196; HC_BAD=$((HC_BAD + 1)) ;;
  esac
  if [[ -t 1 ]]; then printf '\r  \033[1;38;5;%sm%s\033[0m %-18s \033[2m%s\033[0m\033[K\n' "$col" "$mark" "$lab" "$det"
  else printf '  %s %-18s %s\n' "$mark" "$lab" "$det"; fi
}

# Animated health checklist: every important thing is checked one by one
health_anim() {
  local cnt port av days ts res now ago
  HC_OK=0; HC_WARN=0; HC_BAD=0
  wings_check >/dev/null 2>&1
  fire_line 44; glow_line "Health checklist"; fire_line 44; echo ""
  if have_systemd && systemctl is-active --quiet wings 2>/dev/null; then _hc "Wings service" ok "running (systemd)"
  elif pgrep -x wings >/dev/null 2>&1; then _hc "Wings service" ok "running (process)"
  else _hc "Wings service" bad "not running (menu 4 starts it)"; fi
  if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    cnt="$(docker ps -q 2>/dev/null | wc -l)"; _hc "Docker" ok "working, $cnt container(s) running"
  elif command -v docker >/dev/null 2>&1; then _hc "Docker" bad "installed but not working (menu 13)"
  else _hc "Docker" bad "not installed (menu 10 installs it)"; fi
  port="$(cfg_api_port)"; port="${port:-8080}"
  if ss -tln 2>/dev/null | grep -q ":$port "; then _hc "Wings API port" ok "port $port is listening"
  else _hc "Wings API port" warn "port $port is not listening"; fi
  av="$(df -P "$DATA_DIR" 2>/dev/null | awk 'NR==2{gsub("%","",$5); print 100-$5}')"
  if [[ "$av" =~ ^[0-9]+$ ]]; then
    if ((av >= 15)); then _hc "Disk space" ok "$av% free"
    elif ((av >= 5)); then _hc "Disk space" warn "only $av% free"
    else _hc "Disk space" bad "only $av% free"; fi
  else _hc "Disk space" warn "could not be read"; fi
  days="$(cert_days_left)"
  if [[ ! "$days" =~ ^-?[0-9]+$ ]]; then _hc "SSL certificate" warn "none connected (menu 7)"
  elif ((days < 0)); then _hc "SSL certificate" bad "EXPIRED $((-days)) days ago (menu 11)"
  elif ((days < 14)); then _hc "SSL certificate" warn "$days days left (menu 11)"
  else _hc "SSL certificate" ok "$days days left"; fi
  if auto_alive; then _hc "Auto backup" ok "ON (every $(iv_txt))"; else _hc "Auto backup" warn "OFF (menu 1)"; fi
  if [[ -n "$GOFILE_TOKEN" ]]; then _hc "Gofile token" ok "saved"; else _hc "Gofile token" bad "not set (menu 19)"; fi
  if [[ -n "$DISCORD_WEBHOOK_URL" ]]; then _hc "Discord webhook" ok "saved"; else _hc "Discord webhook" warn "not set (optional, menu 18)"; fi
  if [[ -s "$HIST_FILE" ]]; then
    IFS='|' read -r ts res _ < <(tail -n 1 "$HIST_FILE"); now=$(date +%s); ht ago $((now - ts))
    if [[ "$res" == ok ]]; then _hc "Last backup" ok "worked, $ago ago"; else _hc "Last backup" bad "FAILED $ago ago (menu 24)"; fi
  else _hc "Last backup" warn "none recorded yet"; fi
  echo ""
  echo "  $HC_OK ok, $HC_WARN warning(s), $HC_BAD problem(s)"
  if ((HC_BAD == 0 && HC_WARN == 0)); then big_tick "Everything is fine"; fi
}

# Biggest servers: which server folder uses the most space
top_servers() {
  local i lim=8 max pct sz tot=0
  wings_check >/dev/null 2>&1
  fire_line 44; glow_line "Biggest servers"; fire_line 44
  echo "  Scanning the server folders in $DATA_DIR ..."
  if ! srv_scan; then echo "  No server folders found."; return 1; fi
  max=${SRV_SIZE[0]}; ((max < 1)) && max=1
  echo ""
  for ((i = 0; i < ${#SRV_NAME[@]}; i++)); do tot=$((tot + SRV_SIZE[i])); done
  for ((i = 0; i < ${#SRV_NAME[@]} && i < lim; i++)); do
    pct=$(( SRV_SIZE[i] * 100 / max )); hb sz "${SRV_SIZE[i]}"
    anim_bar "${SRV_NAME[i]:0:8}" "$pct" "$sz"
  done
  ((${#SRV_NAME[@]} > lim)) && echo "  ... and $((${#SRV_NAME[@]} - lim)) more server(s)"
  hb sz "$tot"; echo ""; echo "  Total: ${#SRV_NAME[@]} server(s), $sz"
  echo "  Disk : $(df -hP "$DATA_DIR" 2>/dev/null | awk 'NR==2{print $3" used of "$2" ("$4" free)"}')"
}

# Backup history: which backups worked, which failed and when
backup_history() {
  local l ts res num bytes secs note link now ago sz tm total okc bad rate G="" R="" D="" Z=""
  [[ -t 1 ]] && { G=$'\033[1;32m'; R=$'\033[1;31m'; D=$'\033[2m'; Z=$'\033[0m'; }
  fire_line 44; glow_line "Backup history"; fire_line 44
  if [[ ! -s "$HIST_FILE" ]]; then echo "  No backups recorded yet. The history starts with the next backup."; return 0; fi
  now=$(date +%s); echo ""
  while IFS= read -r l; do
    IFS='|' read -r ts res num bytes secs note link <<< "$l"
    ht ago $((now - ts)); hb sz "${bytes:-0}"; ht tm "${secs:-0}"
    if [[ "$res" == ok ]]; then
      printf '  %s✔%s #%-4s %-10s %-9s %s ago\n' "$G" "$Z" "$num" "$sz" "$tm" "$ago"
      [[ -n "$link" ]] && printf '      %s%s%s\n' "$D" "$link" "$Z"
    else
      printf '  %s✖%s failed  %-10s %-9s %s ago\n' "$R" "$Z" "$sz" "$tm" "$ago"
      printf '      %s%s%s\n' "$D" "$note" "$Z"
    fi
    _anim_on && sleep 0.08
  done < <(tail -n 10 "$HIST_FILE" | tac)
  total=$(wc -l < "$HIST_FILE"); okc=$(grep -c '^[0-9]*|ok|' "$HIST_FILE"); bad=$((total - okc)); rate=$((okc * 100 / (total > 0 ? total : 1)))
  echo ""
  echo "  All time: $total backup(s), $okc worked, $bad failed (success rate $rate%)"
  l="$(grep '^[0-9]*|fail|' "$HIST_FILE" | tail -n 1)"
  if [[ -n "$l" ]]; then
    IFS='|' read -r ts res num bytes secs note link <<< "$l"; ht ago $((now - ts))
    echo "  Last failure: $(date -d "@$ts" '+%F %T') ($ago ago) - $note"
  else echo "  No failed backups so far."; fi
}

# ---------------- MENU ----------------
# Clears the whole screen (and the scrollback) so the menu always opens fresh at the top
clear_screen() { [[ -t 1 ]] && printf '\033[2J\033[3J\033[H'; return 0; }
# After an option finishes: wait for Enter, then the screen is cleared and the menu comes back once
pause() { [[ -t 0 ]] && read -r -p $'\nPress Enter to go back to the menu... ' _; return 0; }

menu() {
  local nx cdl
  while true; do
    clear_screen
    echo ""
    fire_line 44
    echo "   Wings Backup & Setup Tool  ($HOST)"
    echo "   $BRAND"
    fire_line 44
    if auto_alive; then
      echo "   Auto backup now: ON ✅  (every $(iv_txt))"
      nx="$(state_get NEXT)"
      [[ "$nx" =~ ^[0-9]+$ ]] && echo "   Next backup at: $(date -d "@$nx" '+%F %T')"
    else echo "   Auto backup now: OFF ❌"; fi
    cdl="$(cert_days_left)"
    if [[ "$cdl" =~ ^-?[0-9]+$ ]]; then if ((cdl >= 0)); then echo "   SSL certificate: $cdl days left"; else echo "   SSL certificate: EXPIRED"; fi; fi
    echo "------------------------------------------"
    echo "   1) Auto backup ON      (choose the minutes yourself, runs in the background)"
    echo "   2) Restore from backup (enter a Gofile link)"
    echo "   3) Auto backup OFF"
    echo "   4) Wings UP            (start + live logs)"
    echo "   5) Wings certificate   (check / remove / connect new)"
    echo "   6) Local Wings         (delete config.yml -> new one in nano)"
    echo "   7) Show status"
    echo "   8) Show logs          (Ctrl+C to stop)"
    echo "   9) Run a test backup now"
    echo "  10) FULL AUTO SETUP     (docker + wings + certificate + firewall)"
    echo "  11) Auto certificate    (Let's Encrypt for Wings)"
    echo "  12) Firewall            (enable + open all ports TCP/UDP)"
    echo "  13) VPS type + Docker   (KVM / LXC / OpenVZ / Docker - is Docker working?)"
    echo "  14) Change backup time  (minutes - works while auto backup is running)"
    echo "  15) Network test        (VPS speed + how long a backup upload takes)"
    echo "  16) Auto backup test    (is everything working?)"
    echo "  17) Backup download test (download a backup + check it, nothing is restored)"
    echo "  18) Discord webhook     (change / verify)"
    echo "  19) Gofile API token    (change / verify)"
    echo "  20) Dashboard           (animated CPU / RAM / disk / Wings / SSL / backup overview)"
    echo "  21) Countdown           (live timer to the next backup)"
    echo "  22) Health checklist    (animated check of everything)"
    echo "  23) Biggest servers     (which server uses the most space)"
    echo "  24) Backup history      (which backups worked, which failed, and when)"
    echo "   0) Exit"
    echo "------------------------------------------"
    read -r -p "Choose: " c || { goodbye; exit 0; }
    case "$c" in [2-8]|1[0-9]|2[0-4]|[cCfFwWgGnNtTvViIdD]) loading "Running option $c" ;; esac
    case "$c" in
      1) ensure_credentials || { pause; continue; }; ask_interval || exit 0; start_auto nofollow; pause ;;
      2) read -r -p "Enter a Gofile link or direct URL: " l || exit 0
         if [[ -n "$l" ]]; then restore_wings "$l"; else echo "No link given, back to the menu."; fi; pause ;;
      3) stop_auto; pause ;;
      4) wings_up; pause ;;
      5) cert_menu ;;
      6) local_wings; pause ;;
      7) status_auto; pause ;;
      8) trap ':' INT; tail -n 40 -f "$LOG_FILE"; trap - INT; echo; pause ;;
      9) ensure_credentials || { pause; continue; }; run_backup; pause ;;
      10|a|A) full_setup; pause ;;
      11|c|C) cert_auto; pause ;;
      12|f|F) firewall_open_all; pause ;;
      13|d|D) vps_check; pause ;;
      14|i|I) change_interval; pause ;;
      15|n|N) net_test; pause ;;
      16|t|T) health_test; pause ;;
      17|v|V) verify_backup; pause ;;
      18|w|W) webhook_setup; pause ;;
      19|g|G) gofile_setup; pause ;;
      20) dashboard; pause ;;
      21) countdown_view || pause ;;
      22) health_anim; pause ;;
      23) top_servers; pause ;;
      24) backup_history; pause ;;
      0) goodbye; exit 0 ;;
      *) echo "Wrong choice. Use a number from 0 to 24."; sleep 1 ;;
    esac
  done
}

case "${1:-}" in
  "")      menu ;;
  auto)    ensure_credentials || exit 1
           if [[ "${2:-}" =~ ^[0-9]+$ ]] && (( ${2} >= 1 )); then set_interval "$2"
           elif [[ -t 0 ]]; then ask_interval || exit 0; fi
           start_auto ;;
  auto-bg) ensure_credentials || exit 1; start_auto nofollow ;;
  stop)    stop_auto ;;
  status)  status_auto ;;
  logs)    tail -n 40 -f "$LOG_FILE" ;;
  test)    ensure_credentials || exit 1; wings_check >/dev/null 2>&1; run_backup ;;
  restore) restore_wings "${2:-}" ;;
  wings-up) wings_up ;;
  setup)   full_setup ;;
  cert-auto) cert_auto ;;
  cert-delete) cert_le_delete ;;
  firewall) firewall_open_all ;;
  interval) change_interval "${2:-}" ;;
  virt)    vps_check ;;
  net-test) net_test ;;
  health)  health_test ;;
  dashboard) dashboard ;;
  countdown) countdown_view ;;
  checklist) health_anim ;;
  servers) top_servers ;;
  history) backup_history ;;
  verify)  verify_backup ;;
  webhook) webhook_setup ;;
  gofile)  gofile_setup ;;
  cert)    cert_menu ;;
  cert-check) cert_check ;;
  report)  issue_report ;;
  local)   local_wings ;;
  loop)    loop ;;
  *) echo "Usage: wingsbackup [setup|auto [minutes]|stop|status|logs|test|restore <link>|wings-up|cert|cert-auto|cert-check|firewall|virt|interval [minutes]|net-test|health|dashboard|countdown|checklist|servers|history|verify|webhook|gofile|local|report]"; exit 1 ;;
esac
EOF_TOOL
if chmod 755 /usr/local/bin/wings-backup.sh.new && bash -n /usr/local/bin/wings-backup.sh.new \
   && mv -f /usr/local/bin/wings-backup.sh.new /usr/local/bin/wings-backup.sh \
   && ln -sf /usr/local/bin/wings-backup.sh /usr/local/bin/wingsbackup; then
  echo "Installed. (To open the menu again run: wingsbackup)"
  if [ "$WAS_ON" = 1 ]; then
    if [ "$BUSY" = 1 ]; then
      echo "Auto backup is ON ✅ and a backup is running right now - it was left untouched (the new version is used from the next restart)."
    elif command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ] && systemctl is-active --quiet wings-autobackup 2>/dev/null; then
      systemctl restart wings-autobackup >/dev/null 2>&1 && echo "Auto backup is ON ✅ - restarted with the new version, the saved timer continues."
    else
      echo "Auto backup is ON ✅ - left running (the new version is used from the next restart)."
    fi
  else echo "Auto backup is OFF. Press 1 in the menu to turn it ON."; fi
  echo "The Discord webhook and the Gofile token are asked when you press 1 (Auto backup ON)."
  echo "Tip: press 10 in the menu for FULL AUTO SETUP (docker + wings + certificate + firewall)."
  if ( : </dev/tty ) 2>/dev/null; then
    wingsbackup </dev/tty
  else
    echo "No terminal found. Open the menu with: wingsbackup"
  fi
else
  rm -f /usr/local/bin/wings-backup.sh.new
  echo "Install FAILED. Run as root: sudo bash wings-backup-install.sh"
fi
