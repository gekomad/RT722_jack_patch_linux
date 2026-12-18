# Realtek RT722 jack patch for Linux

This patch fixes the switching between speakers and headphones during audio playback.

## After a kernel update

First, try unplugging and reconnecting the jack with the new kernel's driver. If the problem returns, build a module for that version.

1. Get the exact release of the running kernel. You can also set `kernel` to the release of another installed kernel.

   ```bash
   cd RT722_jack_patch_linux
   kernel=$(uname -r)
   sudo apt install build-essential patch kmod "linux-headers-$kernel"
   ```

2. Find the source package from which the kernel modules were built. Enable source repositories (`deb-src`) for the same distribution and updates if APT requires them.

   ```bash
   dpkg-query -W -f='${source:Package}=${source:Version}\n' "linux-modules-$kernel"
   ```

   Run `apt source PACKAGE=VERSION` in a directory of your choice, using the printed value. APT extracts the distribution's source code with its patches. The directory to pass to the script is the one containing `sound/soc/codecs`.

3. Build as a normal user.

   ```bash
   ./compile.sh "$kernel" source-generic
   ```

   The script leaves the supplied source files untouched and saves the module in `build/<release>/`. If the patch is already present or the driver has changed and the changes do not apply, the build stops. In that case, try the driver included in the kernel before adapting the patch.

4. Install the module and check which file will be loaded.

   ```bash
   sudo ./module.sh install "$kernel"
   modinfo -k "$kernel" -n snd_soc_rt722_sdca
   ```

   The path should end in `/lib/modules/$kernel/updates/rt722-jack/snd-soc-rt722-sdca.ko`. The script preserves the distribution's original module. The compiled module is unsigned. If the kernel requires signed modules, you must sign it with a trusted key before rebooting.

5. Check whether the driver is included in the initramfs.

   ```bash
   lsinitramfs "/boot/initrd.img-$kernel" | grep 'snd-soc-rt722-sdca\.ko'
   ```

   If a path appears, use `sudo update-initramfs -u -k "$kernel"` to update that image as well. Then reboot into the selected kernel and check that the loaded module version matches the installed one.

   ```bash
   modinfo -F srcversion snd_soc_rt722_sdca
   cat /sys/module/snd_soc_rt722_sdca/srcversion
   systemctl --user is-active headphone-route.service
   ```

   While audio is playing, unplug and reconnect the jack several times. The speakers should mute each time it is plugged in and resume each time it is unplugged.

## Audio routing service

The optional user service in `audio-service/` handles switching active PipeWire/PulseAudio streams between the laptop speakers and headphones. It supports both the older `hw_sofsoundwire` sink names and the `Speaker` / `Headphones` names used by newer SOF profiles. It depends on the ALSA `Headphone Jack` control reporting the correct state.

Install or update it for the current user with:

```bash
install -Dm755 audio-service/headphone-route.sh ~/.local/bin/headphone-route.sh
install -Dm644 audio-service/headphone-route.service ~/.config/systemd/user/headphone-route.service
systemctl --user daemon-reload
systemctl --user enable --now headphone-route.service
systemctl --user restart headphone-route.service
```

## Restore the distribution's driver

```bash
sudo ./module.sh remove "$kernel"
```

If you updated the initramfs for this patch, run `sudo update-initramfs -u -k "$kernel"` again. The original driver will be used after rebooting. If the new kernel causes problems, you can boot a previously installed kernel from **Advanced options** in GRUB.

 
