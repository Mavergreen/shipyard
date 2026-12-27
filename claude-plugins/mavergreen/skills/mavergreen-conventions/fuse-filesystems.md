# FUSE filesystems on Mavericks: what linuxfs learned

For every family product that mounts through macFUSE (linuxfs, vintagefs, and the next one). Read it before writing the
mount options, `fsync`, unmount or the tests. Each rule cost linuxfs a bug, most of them silent data loss, and most shipped or
nearly shipped with every test green. Measured on 10.9.5 with macFUSE 5.5.0-mavericks.33 unless it says otherwise; numbers and
methods are in linuxfs's `docs/DETAILS.md` and `tests/`. **Revisit a rule when** macFUSE's kext moves to a new upstream version.

## Mount options

- **Never pass macFUSE a `blocksize` above 4096.** Its kext divides each request's offset by the blocksize and drops the
  remainder, so a read or write that starts inside a larger block goes to the block's start. No error, and fsck sees nothing.
  linuxfs shipped `blocksize=65536` for a month: 102 of about 150 test files wrong. For speed, report `st_blksize` 65536 instead
  (ext4 writes: about 37 MiB/s with 4096 alone, about 197 with both). A read-only mount reads wrong too.
- **If a user can add options, let exactly one `blocksize` through.** The kext's helper splits on every comma, whatever libfuse's
  escapes say, so a `volname=` or `fsname=` holding `\,blocksize=65536` gets in. Refuse by rule, not by spelling; clean labels too.
- **Decide `daemon_timeout`; don't inherit it.** The default is 60 s, and the volume is declared dead at about twice that: a
  daemon stalled for 75 s lived, one stalled for 135 s lost the volume. A slow stick flushing a full cache gets into that range.

## What "saved" means

- **`sync` never reaches the daemon.** The kext sends FSYNC and FSYNCDIR (F_FULLFSYNC arrives as FSYNC), and nothing at all for
  sync(2). A daemon that keeps changes in memory must write them out by itself a few seconds after the last change, with an upper
  limit under constant change, and do nothing on an idle volume.
- **Don't fix that in the kext.** A wrapper that sends SYNCFS was designed and rejected: private offsets, replies that can reach the
  wrong request, a stuck daemon that would hang `sync`, forced unmount and sleep for the whole Mac, and no gain in truthfulness.
- **On Darwin `fsync` leaves the data in the drive's cache.** At FSYNC, at each journal commit and before unmount returns: write,
  then F_FULLFSYNC on an image file, or `fsync` and then DKIOCSYNCHRONIZECACHE on a device. Count the flushes in a test. Retry a
  flush that fails once: a single EIO turned ext4, Btrfs and APFS read-only.
- **fsync must save the name too.** Mac programs save by writing a temporary file and renaming it over the old one. Linux's own
  ntfs3 and FAT drivers lost such files, contents included, after a successful fsync of both file and directory.
- **Order: data, then the record that points at it, then the old copy's release.** Otherwise a pulled disk shows a deleted
  file's contents, or a freed block reused by one file while another's record still names it.
- **After one failed write, later good data must survive, and fsync must report what did not.** Linux's FAT failed this, and so
  did our first NTFS fix.
- **A page changed through `mmap` with no `msync` is invisible to the daemon** (still absent after 100 s). Document it.
- **Eject is the only "safe to unplug".** Say so, and claim no delay you have not measured on a slow drive.

## Tests that would have caught it

Whole files written and read back through the same mount prove little, and a clean fsck proves nothing about contents.
Start from linuxfs's `tests/data-integrity.sh` and `tests/lib/integrity.py`, on every filesystem and every mount path:

- Access that starts partway: overwrite, append, truncate, holes, `mmap`, SQLite, offsets past 4 GiB, reads of files a remount left
  uncached.
- Unmount cleanly, remount, and compare **every byte of every file**. Then a second reader with no macFUSE in it (Linux).
- Copy the live image right after fsync returns, and midway through work, and check the copy: that is a pulled disk without the panic.
- Refuse one write and one flush, then carry on: later files must survive a clean unmount.
- Little memory, several threads, a drive at 1 MB/s that pauses for 10 s.
- **See each check fail without the fix.** Several of ours passed on the broken build: ext4's own 5 s commit hid a missing flush, a
  check that accepted zeros hid lost data, and a dropped exit status hid a crash.

## Finding and unmounting volumes

- **Tell a mount by its filesystem ID (`f_fsid`), never by its name, and act on that same mount.** Looking up by ID and then
  unmounting by path removed the wrong volume when another was mounted on top, or a parent folder had been renamed.
- **Touch no path that may lie on your volume before asking the mount table.** With a stopped daemon even the shell's `[ -e ]`
  blocks, and SIGKILL does not end it.
- **Drop a record of a mount only on proof that it is gone**, not because `ps` failed or printed the name differently.
- **Labels are any text.** Test a composed `Café`, a decomposed one, `한글`, `ガぎ`, a comma, a tab, a newline and bytes that are not
  UTF-8. HFS+ stores names decomposed, a DiskArbitration rename puts the composed form in the mount table, and 10.9's `tr`, `sed`,
  `cut` and `paste` stop at an invalid byte in a UTF-8 locale. A label must never inject mount options.

## Disk Utility, Finder and DiskArbitration

- **Without MIP, DiskManagement takes a third-party volume name only as 1 to 11 uppercase ASCII characters** (`isValidName`); no key
  in the bundle changes it. `diskutil rename` keeps that rule even with MIP. Finder's rename does not. Give Erase and rename one rule
  set, and take no name that the mount would show differently.
- **Finder shows one message for every refused rename**, EINVAL and ENAMETOOLONG alike: "The name … can't be used".
- **Format through the raw node (`/dev/rdisk…`).** The block node can hide lost writes, so a formatter reports
  success for a volume that is not all there.
- **First Aid's checker exits 0 only for a volume it finished checking.** An I/O error is 8, never clean. Upstream checkers hide read
  errors and guess repairs, so measure each on a damaged volume and a failing disk. Exit 8 reads as "needs to be repaired".
- **Mount read-only what another system still holds**: a dirty volume, a hibernated Windows, or features the driver can't write.
  `$LogFile` 2.0 says that Windows has not let go of an NTFS volume, even with its dirty flag clear.

## Your own Mac

- **Killing `diskimages-helper`, or pulling the file from under an attached image, can panic 10.9.** It very likely did, on
  2026-12-26. Only in a throwaway 10.9 VM. A stuck daemon is safer: SIGSTOP your own, and SIGCONT it afterwards.
- **HFS+ has no sparse files**: a "sparse" 10 GB image takes 10 GB.
- **Have someone else attack it.** Fresh reviewers told to break a change found faults in most of the fixes above after their tests were
  green, one of which lost good data.
