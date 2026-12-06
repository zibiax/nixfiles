#!/usr/bin/env sh

# Screenshot the entire monitor, a selection, or active window and copy the
# image to the clipboard. With --save (CTRL held, see hyprland.lua) it is also
# saved to ~/Pictures/Screenshots.

tmpImage=$(mktemp /tmp/tmpImage.XXXXXXXXXX.png) # Makes a temporary file to save the screenshot to

show_usage() {
	echo "Usage: $(basename "$0") [--monitor|--selection|--active] [--save]" >&2
	echo "Options:"
	echo "  --monitor     Take a screenshot of the active monitor"
	echo "  --selection   Take a screenshot of a rectangle selection"
	echo "  --active      Take a screenshot of the active window"
	echo "  --save        Also save it to ~/Pictures/Screenshots"
}

save=false
[ "$2" = "--save" ] && save=true

case $1 in
# Takes screenshot of active monitor
--monitor)
	grimblast save output "$tmpImage"
	;;
	# Takes screenshot of rectangle selection
--selection)
	grimblast save area "$tmpImage"
	;;
	# Takes screenshot of active window
--active)
	grimblast save active "$tmpImage"
	;;
*)
	show_usage
	exit 1
	;;
esac

# Check file size (if the screenshot was cancelled)
tmpImageSize=$(wc -c <"$tmpImage")

if [ "$tmpImageSize" != 0 ]; then
	canberra-gtk-play -i camera-shutter &
	wl-copy <"$tmpImage"
	if $save; then
		dir="$HOME/Pictures/Screenshots"
		mkdir -p "$dir"
		file="$dir/Screenshot from $(date '+%d.%m.%y %H:%M:%S').png"
		cp "$tmpImage" "$file"
		dunstify -i "$tmpImage" -a "screenshot" "Screenshot Saved" "Copied to the clipboard and saved to ${file#"$HOME"/}"
	else
		dunstify -i "$tmpImage" -a "screenshot" "Screenshot Copied" "Your screenshot has been copied to the clipboard"
	fi
	exit 0
fi

echo "Screenshot cancelled."
exit 1
