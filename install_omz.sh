#!/usr/bin/env bash

set -euo pipefail

ZSH_DIR="${HOME}/.oh-my-zsh"
ZSH_CUSTOM_DIR="${ZSH_CUSTOM:-${ZSH_DIR}/custom}"
ZSHRC="${HOME}/.zshrc"

THEME_NAME="steeef"
PLUGIN_LIST=(
	"git"
	"zsh-autosuggestions"
	"zsh-syntax-highlighting"
)

need_cmd() {
	local cmd="$1"
	if ! command -v "$cmd" >/dev/null 2>&1; then
		echo "[ERROR] Missing required command: ${cmd}" >&2
		exit 1
	fi
}

install_zsh_if_missing() {
	if command -v zsh >/dev/null 2>&1; then
		return
	fi

	echo "[WARN] zsh not found. Trying to install zsh..."

	if command -v apt-get >/dev/null 2>&1; then
		sudo apt-get update
		sudo apt-get install -y zsh
	elif command -v dnf >/dev/null 2>&1; then
		sudo dnf install -y zsh
	elif command -v yum >/dev/null 2>&1; then
		sudo yum install -y zsh
	elif command -v pacman >/dev/null 2>&1; then
		sudo pacman -Sy --noconfirm zsh
	elif command -v zypper >/dev/null 2>&1; then
		sudo zypper --non-interactive install zsh
	elif command -v apk >/dev/null 2>&1; then
		sudo apk add --no-cache zsh
	elif command -v brew >/dev/null 2>&1; then
		brew install zsh
	else
		echo "[ERROR] Could not detect a supported package manager to install zsh." >&2
		echo "[ERROR] Please install zsh manually, then rerun this script." >&2
		exit 1
	fi

	if ! command -v zsh >/dev/null 2>&1; then
		echo "[ERROR] zsh installation attempt failed. Please install zsh manually." >&2
		exit 1
	fi

	echo "[INFO] zsh installed successfully."
}

install_oh_my_zsh() {
	if [ -d "${ZSH_DIR}" ]; then
		echo "[INFO] Oh My Zsh already installed: ${ZSH_DIR}"
		return
	fi

	echo "[INFO] Installing Oh My Zsh..."
	RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
}

install_plugin() {
	local name="$1"
	local repo="$2"
	local target="${ZSH_CUSTOM_DIR}/plugins/${name}"

	if [ -d "${target}" ]; then
		echo "[INFO] Plugin already installed: ${name}"
		return
	fi

	echo "[INFO] Installing plugin: ${name}"
	git clone --depth=1 "${repo}" "${target}"
}

ensure_zshrc_exists() {
	if [ -f "${ZSHRC}" ]; then
		return
	fi

	if [ -f "${ZSH_DIR}/templates/zshrc.zsh-template" ]; then
		echo "[INFO] Creating ~/.zshrc from template"
		cp "${ZSH_DIR}/templates/zshrc.zsh-template" "${ZSHRC}"
		return
	fi

	echo "[INFO] Creating empty ~/.zshrc"
	: >"${ZSHRC}"
}

set_theme() {
	if grep -Eq '^[[:space:]]*ZSH_THEME=' "${ZSHRC}"; then
		sed -i.bak -E "s|^[[:space:]]*ZSH_THEME=.*$|ZSH_THEME=\"${THEME_NAME}\"|" "${ZSHRC}"
	else
		printf "\nZSH_THEME=\"%s\"\n" "${THEME_NAME}" >>"${ZSHRC}"
	fi
}

set_plugins() {
	local tmp
	tmp="$(mktemp)"

	awk '
		BEGIN {
			in_plugins = 0
			plugins_found = 0
		}
		{
			if (in_plugins == 1) {
				if ($0 ~ /\)/) {
					in_plugins = 0
				}
				next
			}

			if ($0 ~ /^[[:space:]]*plugins=\(/) {
				plugins_found = 1
				print "plugins=("
				print "  git"
				print "  zsh-autosuggestions"
				print "  zsh-syntax-highlighting"
				print ")"
				in_plugins = 1
				next
			}

			print $0
		}
		END {
			if (plugins_found == 0) {
				print ""
				print "plugins=("
				print "  git"
				print "  zsh-autosuggestions"
				print "  zsh-syntax-highlighting"
				print ")"
			}
		}
	' "${ZSHRC}" >"${tmp}"

	mv "${tmp}" "${ZSHRC}"
}

dedupe_zshrc() {
	local tmp
	tmp="$(mktemp)"

	awk '
		BEGIN {
			in_plugins = 0
			kept_plugins = 0
			seen_zsh = 0
			seen_theme = 0
			seen_source = 0
			plugin_block = ""
		}
		{
			if (in_plugins == 1) {
				plugin_block = plugin_block $0 ORS
				if ($0 ~ /\)/) {
					in_plugins = 0
					if (kept_plugins == 0) {
						printf "%s", plugin_block
						kept_plugins = 1
					}
					plugin_block = ""
				}
				next
			}

			if ($0 ~ /^[[:space:]]*plugins=\(/) {
				in_plugins = 1
				plugin_block = $0 ORS
				next
			}

			if ($0 ~ /^[[:space:]]*export[[:space:]]+ZSH=/) {
				if (seen_zsh == 0) {
					print $0
					seen_zsh = 1
				}
				next
			}

			if ($0 ~ /^[[:space:]]*ZSH_THEME=/) {
				if (seen_theme == 0) {
					print $0
					seen_theme = 1
				}
				next
			}

			if ($0 ~ /^[[:space:]]*source[[:space:]]+\$ZSH\/oh-my-zsh\.sh([[:space:]]*#.*)?$/) {
				if (seen_source == 0) {
					print $0
					seen_source = 1
				}
				next
			}

			print $0
		}
		END {
			if (in_plugins == 1 && kept_plugins == 0) {
				printf "%s", plugin_block
			}
		}
	' "${ZSHRC}" >"${tmp}"

	mv "${tmp}" "${ZSHRC}"
}

ensure_zsh_var() {
	if grep -Eq '^[[:space:]]*export[[:space:]]+ZSH=' "${ZSHRC}"; then
		return
	fi

	printf "\nexport ZSH=\"%s\"\n" "${ZSH_DIR}" >>"${ZSHRC}"
}

main() {
	install_zsh_if_missing

	need_cmd git
	need_cmd curl
	need_cmd zsh

	install_oh_my_zsh
	ensure_zshrc_exists

	install_plugin "zsh-autosuggestions" "https://github.com/zsh-users/zsh-autosuggestions.git"
	install_plugin "zsh-syntax-highlighting" "https://github.com/zsh-users/zsh-syntax-highlighting.git"

	ensure_zsh_var
	set_theme
	set_plugins
	dedupe_zshrc

	echo "[DONE] Oh My Zsh and plugins installed."
	echo "[DONE] Updated and deduplicated ${ZSHRC} (theme/plugins/source/ZSH)."
	echo "[NEXT] Run: exec zsh"
}

main "$@"
