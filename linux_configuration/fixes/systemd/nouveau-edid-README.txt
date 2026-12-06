Saved monitor EDIDs that nouveau-edid-pin pins on nouveau DisplayPort outputs (Claude for kuhy, 2026-12-06).
asus-vg28uql1a.bin: the 4K ASUS VG28UQL1A, read from card0-DP-1 on 2026-12-06.
Why and how: see the comment at the top of /usr/local/bin/nouveau-edid-pin.
Source (MIT): testsAndMisc linux_configuration/fixes/nouveau_edid_pin.sh, x_output_refresh.sh and systemd/ (unit, udev rule, this README); the .bin is not tracked.
Uninstall: sudo systemctl disable nouveau-edid-pin.service; sudo rm /usr/local/bin/nouveau-edid-pin
  /etc/systemd/system/nouveau-edid-pin.service /etc/udev/rules.d/90-nouveau-edid-pin.rules; sudo rm -r /etc/nouveau-edid;
  sudo systemctl daemon-reload; sudo udevadm control --reload; reboot (or: echo reset | sudo tee /sys/kernel/debug/dri/0/DP-1/edid_override)
Also (2026-12-06): after a DP monitor is plugged in, nouveau-edid-pin runs /usr/local/bin/x-output-refresh
5 s later as the logged-in user, to off/on the other screens (a DP replug once left HDMI mirroring the 4K).
Uninstall that part: sudo rm /usr/local/bin/x-output-refresh (the service then just logs a failed run).
