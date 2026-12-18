#!/bin/zsh --no-rcs

####################################################################################################
#
# swiftDialog Notifications
#
####################################################################################################
#
# Description
#
#   Shows a native macOS notification via swiftDialog, with up to two optional buttons.
#   Can optionally check if the rest of the Jamf policy worked and tack "successful" or "failed"
#   onto the end of the message. Set this script's priority to "After" in the policy.
#
#   Policy Check (Parameter 6):
#     - (blank) or -          No check, message is shown as-is
#     - rcpt:<package ID>     Success if the pkg receipt was written in the last 5 minutes
#                             (find IDs with: pkgutil --pkgs)
#     - log:<full file path>  Failed if the flag file exists, success if it doesn't
#                             (the flag file gets deleted after it's checked)
#     e.g. Message "Google Chrome install" + rcpt:com.google.Chrome
#          shows "Google Chrome install successful" or "Google Chrome install failed"
#
#   Button Actions (Parameters 8 & 10) can be either:
#     - A URL, opens in the default browser or whatever app handles that URL scheme
#     - A shell command, runs when the button is clicked
#   Leave the action blank and the button just dismisses the notification.
#
####################################################################################################
#
# HISTORY
#
#   Version 1.0.0, 12.17.2026, Mike Fredette (@beatlemike)
#
####################################################################################################

####################################################################################################
#
# Global Variables
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Jamf Parameters
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

title="${4}"                            # Parameter 4: Title (required)
message="${5}"                          # Parameter 5: Message (required)
policy_check="${6}"                     # Parameter 6: Policy Check, blank/-, rcpt:<pkg ID>, or log:<file path>
button1_text="${7}"                     # Parameter 7: Button 1 Text (optional)
button1_action="${8}"                   # Parameter 8: Button 1 Action (optional)
button2_text="${9}"                     # Parameter 9: Button 2 Text (optional)
button2_action="${10}"                  # Parameter 10: Button 2 Action (optional)
style="${11:-"banner"}"                 # Parameter 11: Notification Style, alert or banner (defaults to banner)

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# swiftDialog
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

dialog_binary="/usr/local/bin/dialog"

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Policy Check
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

success_word="successful"   # Added to the end of the message if the check passes
fail_word="failed"          # Added to the end of the message if the check fails
receipt_window=300          # How recent (in seconds) a receipt has to be to count, 300 = 5 minutes

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# User
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Get the logged in user and their home folder
logged_in_user=$(/usr/bin/stat -f %Su /dev/console)
user_home=$(/usr/bin/dscl . -read "/Users/$logged_in_user" NFSHomeDirectory | /usr/bin/awk '{print $2}')

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Use the user's Logs folder if someone's logged in, otherwise the system Logs folder
if [[ -z "$logged_in_user" || "$logged_in_user" == "root" || "$logged_in_user" == "loginwindow" ]]; then
	log_dir="/Library/Logs/ORG"
else
	log_dir="$user_home/Library/Logs/ORG"
fi
log_name="swiftDialog Notifications $(/bin/date "+%Y-%m-%d %H.%M.%S").log"
logfile="$log_dir/$log_name"

####################################################################################################
#
# Functions
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Logs a timestamped message to terminal
logMe() {
	local msg="$1"
	local notimestamp="$2"

	if [[ -z "$msg" || -n "$notimestamp" ]]; then
		echo "$msg"
		[[ -n "$logfile" ]] && echo "$msg" >> "$logfile"
		return
	fi

	local ts
	ts=$(date "+%b %e %T")

	echo "$ts $msg"
	[[ -n "$logfile" ]] && echo "$ts $msg" >> "$logfile"
}

# Logs a success message
logSuccess() {
	logMe "✅ $1"
}

# Logs a warning message
logWarn() {
	logMe "⚠️ $1"
}

# Logs an error message
logError() {
	logMe "❌ $1"
}

# Logs the closing banner and exits with the given code
exitScript() {
	logMe ""
	logMe "================================================================" "banner"
	if [[ "$1" -eq 0 ]]; then
		logMe " ✅ swiftDialog Notifications Complete" "banner"
	else
		logMe " ❌ swiftDialog Notifications Failed ($1)" "banner"
	fi
	logMe "================================================================" "banner"

	exit "$1"
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Policy Check
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Check a pkg receipt
checkReceipt() {
	local receipt_id="${policy_check#rcpt:}"    # Strip "rcpt:" off the front
	local install_time
	install_time=$( /usr/sbin/pkgutil --pkg-info "${receipt_id}" 2>/dev/null | /usr/bin/awk '/install-time/ { print $2 }' )
	local now=$( /bin/date +%s )

	logMe "Checking receipt: ${receipt_id}"

	# pass if it exists and was written within the receipt window
	if [[ -z "${install_time}" ]]; then
		logError "No receipt found"
		return 1
	elif (( now - install_time > receipt_window )); then
		logError "Older than ${receipt_window} seconds"
		return 1
	fi

	logSuccess "Receipt is recent"
	return 0
}

# Check a flag file: fail if it exists (and clean it up), pass if it doesn't
checkFlagFile() {
	local flag_file="${policy_check#log:}"      # Strip "log:" off the front

	logMe "Checking flag file: ${flag_file}"

	if [[ -f "${flag_file}" ]]; then
		logError "Flag file found, removing it"
		/bin/rm -f "${flag_file}"
		return 1
	fi

	logSuccess "No flag file found"
	return 0
}

####################################################################################################
#
# Do The Thing
#
####################################################################################################

/bin/mkdir -p "$log_dir"
[[ "$log_dir" == "$user_home"* ]] && /usr/sbin/chown -R "$logged_in_user" "$log_dir"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Begin Log
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "================================================================" "banner"
logMe " swiftDialog Notifications" "banner"
logMe "================================================================" "banner"
logMe ""

# No swiftDialog or nobody logged in? Skip the notification and exit clean.
if [[ ! -x "${dialog_binary}" || -z "$logged_in_user" || "$logged_in_user" == "root" || "$logged_in_user" == "loginwindow" ]]; then
	logWarn "swiftDialog missing or no user logged in; not showing notification"
	exitScript 0
fi

logSuccess "Logged in user: $logged_in_user"
logSuccess "User home: $user_home"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Policy Check
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Policy Check" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

# Run whichever check Parameter 6 asked for, then tack the result onto the message
case "${policy_check}" in
	rcpt:*)
		if checkReceipt; then message="${message} ${success_word}."; else message="${message} ${fail_word}."; fi
		;;
	log:*)
		if checkFlagFile; then message="${message} ${success_word}."; else message="${message} ${fail_word}."; fi
		;;
	*)
		logMe "No policy awareness"
		;;
esac
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Build & Show Notification
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Notification" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

# Start with the required options, only tack on buttons that were actually filled in
dialog_options=( --notification --style "${style}" --title "${title}" --message "${message}" )
[[ -n "${button1_text}" ]]   && dialog_options+=( --button1text "${button1_text}" )
[[ -n "${button1_action}" ]] && dialog_options+=( --button1action "${button1_action}" )
[[ -n "${button2_text}" ]]   && dialog_options+=( --button2text "${button2_text}" )
[[ -n "${button2_action}" ]] && dialog_options+=( --button2action "${button2_action}" )

logMe "Style: ${style}"
logMe "Title: ${title}"
logMe "Message: ${message}"
logMe "Buttons: ${button1_text:-none} / ${button2_text:-none}"
logMe ""

# Show it, and log whether dialog actually pulled it off
if "${dialog_binary}" "${dialog_options[@]}"; then
	logSuccess "Notification sent"
else
	logError "Notification failed (dialog exit code: $?)"
fi

####################################################################################################
#
# Exit
#
####################################################################################################

exitScript 0