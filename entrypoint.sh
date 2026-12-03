#!/bin/sh

BOXJSON_DIR=${BOXJSON_DIR:-""}
FULL_DIR="${GITHUB_WORKSPACE}${BOXJSON_DIR}"
BOX_JSON_FILE="${FULL_DIR}/box.json"
DO_ENV_SUBSTITUTION="${DO_ENV_SUBSTITUTION:-"true"}"
FORCE=${INPUT_FORCE:-"false"}
IGNORE_TIMEOUTS=${INPUT_IGNORE_TIMEOUTS:-"false"}

if [[ "$FORCE" != "true" ]] ; then
	FORCE="false"
fi

if [[ -z "$INPUT_FORGEBOX_USER" ]] || [[ -z "$INPUT_FORGEBOX_PASS" ]] ; then
	echo "Forgebox environment variables not set. Please set both FORGEBOX_USER and FORGEBOX_PASS environment variables to use this action."
	exit 1
fi

if [[ -f $BOX_JSON_FILE ]] ; then
	if [[ "$DO_ENV_SUBSTITUTION" == "true" ]] ; then
		envsubst < $BOX_JSON_FILE > $BOX_JSON_FILE.substituted
		mv $BOX_JSON_FILE.substituted $BOX_JSON_FILE
	fi

	echo "Publishing box.json to Forgebox:"
	echo "--------------------------------"
	cat $BOX_JSON_FILE
	echo "--------------------------------"

	box forgebox login username="$INPUT_FORGEBOX_USER" password="$INPUT_FORGEBOX_PASS" || exit 1;
	output=$(box publish directory="$FULL_DIR" force="$FORCE" 2>&1)
	result=$?

	echo "$output"

	if [ $result -ne 0 ]; then
		slug=$(grep -o '"slug"[[:space:]]*:[[:space:]]*"[^"]*"' "$BOX_JSON_FILE" | head -n 1 | sed -E 's/.*"([^"]*)"$/\1/')
		location=$(grep -o '"location"[[:space:]]*:[[:space:]]*"[^"]*"' "$BOX_JSON_FILE" | head -n 1 | sed -E 's/.*"([^"]*)"$/\1/')
		published="false"

		if [[ -n "$slug" && -n "$location" ]]; then
			echo "Publish command returned an error. Checking ForgeBox for slug: ${slug}, downloadURL: ${location}"

			show_file="/tmp/forgebox-show.json"
			for attempt in 1 2; do
				box forgebox show slug="$slug" json=true > "$show_file" 2>&1
				show_result=$?

				if tr -d '[:space:]' < "$show_file" | grep -F -q -- "$location"; then
					echo "ForgeBox lists version with downloadURL ${location}. Treating publish as successful."
					published="true"
					break
				fi

				if [[ "$attempt" -eq 1 && "$show_result" -eq 0 ]]; then
					echo "ForgeBox response did not contain ${location}. Waiting 10 seconds before checking again..."
					sleep 10
					continue
				fi

				if [[ "$show_result" -eq 0 ]]; then
					echo "ForgeBox response did not contain ${location}"
				else
					echo "ForgeBox show command returned an error:"
					cat "$show_file"
				fi
				break
			done
			rm -f "$show_file"
		else
			echo "Could not read slug or location from $BOX_JSON_FILE to verify the ForgeBox publish."
		fi

		if [[ "$published" != "true" ]]; then
			if [[ "$output" == *"408 Request Time-out"*  &&  "$IGNORE_TIMEOUTS" == "true" ]] ; then
				echo "IGNORING timeout from forgebox due to IGNORE_TIMEOUTS flag".
			else
				exit 1
			fi
		fi
	fi

	echo ""
	echo "------------------"
	echo "ALL DONE. SUCCESS."
	echo "------------------"
	echo ""
else
	echo "No box.json file found at: $BOX_JSON_FILE. Not publishing."
	exit 1
fi