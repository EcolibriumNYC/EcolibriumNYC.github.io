# Source this, then: open_in_wave <file.html or http://address>
# Inside Wave, opens the page in a new pane with wsh; otherwise says where it is.
open_in_wave() {
  local page wsh
  case $1 in http*) page=$1 ;; *) page="file://$(realpath "$1")" ;; esac
  # Wave's own shell setup trades the block's one-time swap token for wsh's
  # credentials; a widget's command doesn't run that setup, so do it here.
  wsh=$(command -v wsh || echo "${WAVETERM_DATA_HOME:-$HOME/.local/share/waveterm}/bin/wsh")
  if [ -z "${WAVETERM_JWT:-}" ] && [ -n "${WAVETERM_SWAPTOKEN:-}" ] && [ -x "$wsh" ]; then
    eval "$("$wsh" token "$WAVETERM_SWAPTOKEN" bash 2> /dev/null)" || true
  fi
  if [ -n "${WAVETERM_JWT:-}" ] && [ -x "$wsh" ] && "$wsh" web open "$page"; then
    echo "Opened in a new pane."
  else
    echo "Open $page in a browser"
  fi
}
