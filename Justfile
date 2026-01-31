set shell := ["bash", "-eu", "-o", "pipefail", "-c"]

manifest := "com.local.urlqueue.json"
target := "~/.mozilla/native-messaging-hosts/com.local.urlqueue.json"

sync-native-host:
	@mkdir -p ~/.mozilla/native-messaging-hosts
	@nix build .#urlq-native-host-manifest -o {{target}}
	@echo "built {{target}}"
