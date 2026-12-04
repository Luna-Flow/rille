# rille_run: the one way the procedures invoke rille.
#
#   . /abs/skill/scripts/rille-run.sh
#   rille_run <class> <rille arguments...>
#
# <class> names the authority the command needs, and so the policy it runs
# under: readonly | query | artifact | ledger | ledger-module (references/
# commands.md, "Policies"). P00 chooses the mode once, by setting:
#
#   RILLE_MODE=wasm   RILLE_WASM=/abs/rille.wasm   RILLE_POLICY_DIR=/abs/policies
#       runs `moonrun --policy "$RILLE_POLICY_DIR/<class>.json" "$RILLE_WASM" ...`;
#       the policy is enforced by moonrun.
#   RILLE_MODE=native RILLE_EXE=/abs/rille.exe
#       runs `"$RILLE_EXE" ...` with the invoking user's permissions; the class
#       is checked and recorded but no policy is enforced.
#
# Every argument is passed through as one word: nothing is split, globbed or
# evaluated, so paths with spaces or non-ASCII characters and notes with shell
# metacharacters arrive unchanged. The runner's own refusals (no mode, an
# unknown class, a relative path, a missing policy file) print one line on
# stderr and return 125 without starting rille; every other status is rille's
# own (references/troubleshooting.md).
#
# Works in bash and zsh.

rille_run() {
  if [ "$#" -lt 1 ]; then
    printf '%s\n' 'rille_run: usage: rille_run <readonly|query|artifact|ledger|ledger-module> <arguments...>' >&2
    return 125
  fi
  local rille_class="$1"
  shift
  case "$rille_class" in
    readonly | query | artifact | ledger | ledger-module) ;;
    *)
      printf 'rille_run: unknown operation class: %s\n' "$rille_class" >&2
      return 125
      ;;
  esac
  case "${RILLE_MODE-}" in
    wasm)
      case "${RILLE_WASM-}" in
        /*) ;;
        *)
          printf 'rille_run: RILLE_WASM must be an absolute path, got: %s\n' "${RILLE_WASM-}" >&2
          return 125
          ;;
      esac
      case "${RILLE_POLICY_DIR-}" in
        /*) ;;
        *)
          printf 'rille_run: RILLE_POLICY_DIR must be an absolute path, got: %s\n' "${RILLE_POLICY_DIR-}" >&2
          return 125
          ;;
      esac
      local rille_policy="$RILLE_POLICY_DIR/$rille_class.json"
      if [ ! -f "$rille_policy" ]; then
        printf 'rille_run: no policy for class %s: %s\n' "$rille_class" "$rille_policy" >&2
        return 125
      fi
      moonrun --policy "$rille_policy" "$RILLE_WASM" "$@"
      ;;
    native)
      case "${RILLE_EXE-}" in
        /*) ;;
        *)
          printf 'rille_run: RILLE_EXE must be an absolute path, got: %s\n' "${RILLE_EXE-}" >&2
          return 125
          ;;
      esac
      "$RILLE_EXE" "$@"
      ;;
    *)
      printf 'rille_run: RILLE_MODE must be wasm or native, got: %s\n' "${RILLE_MODE-}" >&2
      return 125
      ;;
  esac
}
