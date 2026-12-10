#!/bin/zsh
# Runs the in-app self-test against a fresh store in /tmp. Exit code 0 when every check passed.
# APP_LANG=fr tools/selftest.sh runs it in French.
set -u
rm -rf ~/Library/Saved\ Application\ State/com.mathieuares.renchan.savedState
store=/tmp/RenChan-self.json
rm -rf $store ${store:r}.log ${store:r}-data /tmp/RenChan-self-shelf
# The language goes before --selftest: AppKit reads "--selftest -AppleLanguages" as one setting and the test never starts.
lang_args=()
[ -n "${APP_LANG:-${APP_LANGUAGE:-}}" ] && lang_args=(-AppleLanguages "(${APP_LANG:-${APP_LANGUAGE:-}})")
APP_STORE=$store ~/Applications/RenChan.app/Contents/MacOS/RenChan $lang_args --selftest
