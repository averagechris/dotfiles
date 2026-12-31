#!/usr/bin/env bash
# Edit agenix secrets with fzf selection and pre-populated content
#
# Usage:
#   ./recreate-secrets.sh           # Interactive fzf selection
#   ./recreate-secrets.sh --all     # Edit all secrets sequentially
#   ./recreate-secrets.sh <secret>  # Edit a specific secret
#
# Set AGENIX_IDENTITY to decrypt with a specific identity instead of agenix's
# default SSH keys, for example a post-quantum key (see docs/agenix.md):
#   AGENIX_IDENTITY=~/.config/age/suremac-pq.key ./recreate-secrets.sh <secret>

set -euo pipefail

# Resolve AGENIX_IDENTITY against the caller's directory before the cd below.
if [[ -n "${AGENIX_IDENTITY:-}" ]]; then
    # shellcheck disable=SC2088  # matching a literal "~/" prefix
    case "$AGENIX_IDENTITY" in
        "~/"*) AGENIX_IDENTITY="$HOME/${AGENIX_IDENTITY#\~/}" ;;
        /*) ;;
        *) AGENIX_IDENTITY="$PWD/$AGENIX_IDENTITY" ;;
    esac
    export AGENIX_IDENTITY
fi

cd "$(dirname "$0")"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# All known secrets (add new ones here)
SECRETS=(
  "openrouter-api-key-work.age"
  "openrouter-api-key-personal.age"
  "granola-token.age"
  "t3code-speech-words-work.age"
  "cachix-auth-token.age"
  "thorny/zeroclaw-env.age"
)

AGENIX_ARGS=()
if [[ -n "${AGENIX_IDENTITY:-}" ]]; then
    AGENIX_ARGS=(-i "$AGENIX_IDENTITY")
fi

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

if ! command -v agenix >/dev/null; then
    log_error "agenix not found. Run inside the repo devShell (direnv exec . ./recreate-secrets.sh)."
    exit 1
fi

# Remove the active decrypted temp file on exit (including fatal SIGINT/SIGTERM)
# while preserving Bash's wait-and-cooperative-exit behavior for editors like vim.
tmpfile=""
cleanup() { [[ -z "$tmpfile" ]] || rm -f "$tmpfile"; }
trap cleanup EXIT

# Edit a single secret with pre-populated content
edit_secret() {
    local secret="$1"
    tmpfile=$(mktemp)

    echo -e "${BLUE}Editing:${NC} $secret"

    # Decrypt existing content. Never open an empty buffer over a secret we
    # cannot read: saving it would replace the real value.
    if [[ -f "$secret" ]]; then
        if ! agenix -d "$secret" ${AGENIX_ARGS[@]+"${AGENIX_ARGS[@]}"} > "$tmpfile"; then
            log_error "Could not decrypt $secret. Set AGENIX_IDENTITY to an identity that can read it."
            return 1
        fi
        log_info "Pre-populated with existing decrypted content"
    else
        log_info "New secret - starting with empty buffer"
    fi

    local original_sum
    original_sum=$(md5sum "$tmpfile" | cut -d' ' -f1)

    # main() calls this function in an && || list, which disables set -e.
    if ! ${EDITOR:-vim} "$tmpfile"; then
        log_error "Editor failed; $secret is unchanged."
        return 1
    fi

    if [[ ! -s "$tmpfile" ]]; then
        log_warn "Empty content - skipping $secret"
        return 1
    fi

    if [[ "$original_sum" == "$(md5sum "$tmpfile" | cut -d' ' -f1)" ]] && [[ -f "$secret" ]]; then
        log_info "No changes made - skipping re-encryption"
        return 0
    fi

    # With non-TTY stdin, agenix -e replaces the cleartext with stdin.
    if ! agenix -e "$secret" ${AGENIX_ARGS[@]+"${AGENIX_ARGS[@]}"} < "$tmpfile"; then
        log_error "agenix could not save $secret; it is unchanged. Check its rule and recipients in secrets.nix."
        return 1
    fi

    echo -e "${GREEN}✓${NC} Saved $secret"
}

# Main logic
main() {
    local selected_secrets=()
    
    if [[ $# -eq 1 ]] && [[ "$1" != "--all" ]]; then
        # Single secret specified
        selected_secrets=("$1")
    elif [[ "${1:-}" == "--all" ]]; then
        # All secrets
        selected_secrets=("${SECRETS[@]}")
    else
        # Interactive fzf selection
        if ! command -v fzf &> /dev/null; then
            log_error "fzf is required for interactive selection. Install it or specify a secret."
            exit 1
        fi
        
        # Build preview showing if file exists and if decryptable
        # shellcheck disable=SC2016  # {} is fzf placeholder, not shell variable
        local preview_cmd='
            secret={}
            if [[ -f "$secret" ]]; then
                echo "Status: EXISTS"
                echo ""
                if [[ -n "${AGENIX_IDENTITY:-}" ]]; then
                    content=$(agenix -d "$secret" -i "$AGENIX_IDENTITY" 2>/dev/null)
                else
                    content=$(agenix -d "$secret" 2>/dev/null)
                fi
                if [[ $? -eq 0 ]]; then
                    echo "--- Decrypted content (first 20 lines) ---"
                    echo "$content" | head -20
                else
                    echo "--- Cannot decrypt (no matching key) ---"
                fi
            else
                echo "Status: NEW (does not exist yet)"
            fi
        '
        
        log_info "Select secrets to edit (TAB to select, ENTER to confirm):"
        echo ""
        
        local selected
        selected=$(printf '%s\n' "${SECRETS[@]}" | fzf --multi \
            --header="Select secrets to edit (TAB=select, CTRL-A=all, ENTER=confirm)" \
            --preview="$preview_cmd" \
            --preview-window=right:50%:wrap \
            --bind="ctrl-a:select-all" \
            --bind="ctrl-d:deselect-all" \
            --height=80% \
            --border \
            --prompt="Secrets> " || true)
        
        if [[ -z "$selected" ]]; then
            log_info "No secrets selected. Exiting."
            exit 0
        fi
        
        while IFS= read -r secret; do
            [[ -n "$secret" ]] && selected_secrets+=("$secret")
        done <<< "$selected"
    fi
    
    echo ""
    log_info "Editing ${#selected_secrets[@]} secret(s)..."
    echo ""
    
    local success=0
    local failed=0
    
    for secret in "${selected_secrets[@]}"; do
        echo "----------------------------------------"
        edit_secret "$secret" && success=$((success + 1)) || failed=$((failed + 1))
        cleanup
        tmpfile=""
        echo ""
    done
    
    echo "----------------------------------------"
    log_info "Done! Edited: $success, Skipped: $failed"
    [[ $failed -eq 0 ]] || exit 1
}

main "$@"
