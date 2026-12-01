#!/bin/sh
set -eu

resource_dir="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
destination="$resource_dir/Secrets.plist"

if [ "$CONFIGURATION" = Debug ] && [ "$PLATFORM_NAME" = iphonesimulator ] && [ -f "$SRCROOT/Secrets.plist" ]; then
    mkdir -p "$resource_dir"
    install -m 600 "$SRCROOT/Secrets.plist" "$destination"
else
    rm -f "$destination"
fi
