-- Lays out the window of Bellboy's disk image in Finder: no toolbar or bars, the background picture,
-- and the two icons on the carpet. Finder saves this in the image, so everyone who opens it sees the same.
-- The numbers come from DiskImageLayout in Tools/DiskImageArt.swift; Tools/release.sh passes them in.
on run {volumeName, windowWidth, windowHeight, iconSize, appX, appY, applicationsX, applicationsY}
	tell application "Finder"
		tell disk volumeName
			open
			set theWindow to container window
			set current view of theWindow to icon view
			set toolbar visible of theWindow to false
			set statusbar visible of theWindow to false
			try
				set pathbar visible of theWindow to false
			end try
			set bounds of theWindow to {200, 140, 200 + (windowWidth as integer), 140 + (windowHeight as integer)}
			set viewOptions to icon view options of theWindow
			set arrangement of viewOptions to not arranged
			set icon size of viewOptions to (iconSize as integer)
			set text size of viewOptions to 13
			set label position of viewOptions to bottom
			set shows item info of viewOptions to false
			set shows icon preview of viewOptions to false
			set background picture of viewOptions to file ".background:background.tiff"
			set position of item "Bellboy.app" of theWindow to {appX as integer, appY as integer}
			set position of item "Applications" of theWindow to {applicationsX as integer, applicationsY as integer}
			close
			open
			update without registering applications
			delay 1
			close
		end tell
	end tell
end run
