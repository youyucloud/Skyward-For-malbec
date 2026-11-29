//! Recovery image packer for Skyward For malbec.
//!
//! This is a trimmed build of skyward-pack 0.5.1's Recovery subcommand. The
//! upstream packer also carries the stock-package downloader and the
//! "described" extractor; those pull in C libraries (zstd, lz4-sys, ring).
//! A recovery port needs only the image path, so this binary keeps the same
//! code but drops those subcommands. It also carries two small helpers the
//! build script needs: extract and list.
//!
//! Windows note: skyward-bootimg's Unix-only unpack-to-filesystem functions
//! are gated behind cfg(unix); the recovery path never calls them. The
//! ramdisk is compressed in process with lz4_flex (legacy framing), so no
//! external lz4 tool is needed.

use anyhow::{bail, ensure, Context, Result};
use sha2::{Digest, Sha256};
use skyward_bootimg::{BootImage, Ramdisk};
use skyward_config::ramdisk as paths;
use std::fs::File;
use std::io::{Read, Seek, SeekFrom};
use std::path::{Path, PathBuf};

mod avb;

const TASK_PROFILES: &[u8] = include_bytes!("task_profiles.json");
const MTP_RC: &[u8] = include_bytes!("mtp.rc");

fn main() -> Result<()> {
    let argv: Vec<String> = std::env::args().skip(1).collect();
    if argv.is_empty() {
        bail!("usage: skyward-pack-mini <recovery|extract|list> ...");
    }
    let first = argv[0].clone();
    let (mode, start) = if first.starts_with("--") { ("recovery".to_string(), 0) } else { (first, 1) };
    let args: Vec<String> = argv[start..].to_vec();
    match mode.as_str() {
        "recovery" => recovery(args),
        "extract" => extract(args),
        "list" => list(args),
        other => bail!("unknown mode {other}; use recovery, extract or list"),
    }
}

fn next_value(it: &mut impl Iterator<Item = String>, flag: &str) -> Result<String> {
    it.next().with_context(|| format!("{flag} needs a value"))
}

fn recovery(args: Vec<String>) -> Result<()> {
    let mut stock: Option<PathBuf> = None;
    let mut binary: Option<PathBuf> = None;
    let mut system_init: Option<PathBuf> = None;
    let mut config: Option<PathBuf> = None;
    let mut font: Option<PathBuf> = None;
    let mut mono: Option<PathBuf> = None;
    let mut mono_license: Option<PathBuf> = None;
    let mut overlay: Option<PathBuf> = None;
    let mut out: Option<PathBuf> = None;

    let mut it = args.into_iter();
    while let Some(arg) = it.next() {
        match arg.as_str() {
            "--stock" => stock = Some(PathBuf::from(next_value(&mut it, "--stock")?)),
            "--binary" => binary = Some(PathBuf::from(next_value(&mut it, "--binary")?)),
            "--system-init" => system_init = Some(PathBuf::from(next_value(&mut it, "--system-init")?)),
            "--config" => config = Some(PathBuf::from(next_value(&mut it, "--config")?)),
            "--font" => font = Some(PathBuf::from(next_value(&mut it, "--font")?)),
            "--mono" => mono = Some(PathBuf::from(next_value(&mut it, "--mono")?)),
            "--mono-license" => mono_license = Some(PathBuf::from(next_value(&mut it, "--mono-license")?)),
            "--overlay" => overlay = Some(PathBuf::from(next_value(&mut it, "--overlay")?)),
            "--out" => out = Some(PathBuf::from(next_value(&mut it, "--out")?)),
            other => bail!("unknown argument {other}"),
        }
    }

    let stock = stock.context("--stock is required")?;
    let binary = binary.context("--binary is required")?;
    let system_init = system_init.context("--system-init is required")?;
    let config = config.context("--config is required")?;
    let font = font.context("--font is required")?;
    let mono = mono.context("--mono is required")?;
    let mono_license = mono_license.context("--mono-license is required")?;
    let out = out.context("--out is required")?;

    let size = partition_size(&stock)?;
    let mut img = BootImage::read(&stock)?;
    let mut rd = Ramdisk::decode(&img.ramdisk)?;
    if let Some(e) = rd.entries.iter().find(|e| e.name == "FFiles" || e.name.starts_with("twres")) {
        bail!("{} holds {}, which is not a stock recovery", stock.display(), e.name);
    }
    skyward_config::DeviceConfig::load(&config)?;
    let read = |p: &PathBuf| std::fs::read(p).with_context(|| format!("read {}", p.display()));
    rd.replace(paths::RECOVERY, read(&binary)?)?;
    let (_, recovery) = paths::RECOVERY.rsplit_once('/').expect("the recovery binary is in a folder");
    for command in paths::COMMANDS {
        rd.link(command, recovery)?;
    }
    rd.link("system/bin/skyward", recovery)?;
    rd.add(paths::SYSTEM_INIT, 0o755, read(&system_init)?)?;
    rd.add(paths::CONFIG, 0o644, read(&config)?)?;
    rd.add(paths::FONT, 0o644, read(&font)?)?;
    rd.add(paths::MONO, 0o644, read(&mono)?)?;
    rd.add(paths::MONO_LICENSE, 0o644, read(&mono_license)?)?;
    if rd.find(paths::TASK_PROFILES).is_none() {
        rd.add(paths::TASK_PROFILES, 0o644, TASK_PROFILES.to_vec())?;
    }
    rd.add(paths::MTP_RC, 0o644, MTP_RC.to_vec())?;
    if let Some(dir) = overlay {
        add_overlay(&mut rd, &dir)?;
    }
    let stock_props = rd
        .find(paths::PROP_DEFAULT)
        .with_context(|| format!("{} is not in the ramdisk", paths::PROP_DEFAULT))?
        .data
        .clone();
    let mut props = without(&stock_props, &BUILD_VERSION);
    props.extend_from_slice(b"\nro.secure=0\nro.adb.secure=0\nro.debuggable=1\nro.ota.allow_downgrade=true\nro.product.device=malbec\n");
    rd.replace(paths::PROP_DEFAULT, props)?;
    img.ramdisk = rd.encode()?;
    // The malbec bootloader leaves recovery enforcing; ask init for
    // permissive before the policy is applied. The boot image cmdline is
    // appended to the bootloader's own, so this is the last word.
    let mut boot_cmdline = Box::new([0u8; 512 + 1024]);
    let selinux = b"androidboot.selinux=permissive";
    boot_cmdline[..selinux.len()].copy_from_slice(selinux);
    img.header.cmdline = boot_cmdline;
    let bytes = img.to_bytes()?;
    let digest = Sha256::digest(&bytes);
    let out_bytes = avb::footed(&bytes, "recovery", size, &digest)?;
    std::fs::write(&out, out_bytes).with_context(|| format!("write {}", out.display()))?;
    println!(
        "wrote {} ({} bytes kernel, {} bytes ramdisk, {} bytes in all)",
        out.display(),
        img.kernel.len(),
        img.ramdisk.len(),
        size
    );
    Ok(())
}

fn extract(args: Vec<String>) -> Result<()> {
    let mut image: Option<PathBuf> = None;
    let mut path: Option<String> = None;
    let mut out: Option<PathBuf> = None;
    let mut it = args.into_iter();
    while let Some(arg) = it.next() {
        match arg.as_str() {
            "--image" => image = Some(PathBuf::from(next_value(&mut it, "--image")?)),
            "--path" => path = Some(next_value(&mut it, "--path")?),
            "--out" => out = Some(PathBuf::from(next_value(&mut it, "--out")?)),
            other => bail!("unknown argument {other}"),
        }
    }
    let image = image.context("--image is required")?;
    let path = path.context("--path is required")?;
    let out = out.context("--out is required")?;
    let img = BootImage::read(&image)?;
    let rd = Ramdisk::decode(&img.ramdisk)?;
    let e = rd.find(&path).with_context(|| format!("{path} is not in the ramdisk"))?;
    if let Some(parent) = out.parent() {
        if !parent.as_os_str().is_empty() {
            std::fs::create_dir_all(parent).with_context(|| format!("make {}", parent.display()))?;
        }
    }
    std::fs::write(&out, &e.data).with_context(|| format!("write {}", out.display()))?;
    println!("wrote {} ({} bytes, mode {:06o})", out.display(), e.data.len(), e.mode);
    Ok(())
}

fn list(args: Vec<String>) -> Result<()> {
    let mut image: Option<PathBuf> = None;
    let mut it = args.into_iter();
    while let Some(arg) = it.next() {
        match arg.as_str() {
            "--image" => image = Some(PathBuf::from(next_value(&mut it, "--image")?)),
            other => bail!("unknown argument {other}"),
        }
    }
    let image = image.context("--image is required")?;
    let img = BootImage::read(&image)?;
    println!("header v{}  kernel {} bytes  ramdisk {} bytes", img.header.header_version(), img.kernel.len(), img.ramdisk.len());
    let rd = Ramdisk::decode(&img.ramdisk)?;
    for e in &rd.entries {
        println!("{:06o} {:>5}:{:<5} {:>10}  {}", e.mode, e.uid, e.gid, e.data.len(), e.name);
    }
    println!("{} entries", rd.entries.len());
    Ok(())
}

/// Replace files from a directory tree, using its paths as archive paths.
/// Existing entries keep their owner and mode; new files are root-owned 0644.
fn add_overlay(rd: &mut Ramdisk, root: &Path) -> Result<()> {
    fn walk(rd: &mut Ramdisk, root: &Path, dir: &Path) -> Result<()> {
        for entry in std::fs::read_dir(dir).with_context(|| format!("read dir {}", dir.display()))? {
            let entry = entry.with_context(|| format!("read dir {}", dir.display()))?;
            let path = entry.path();
            if path.is_dir() {
                walk(rd, root, &path)?;
            } else if path.is_file() {
                let rel = path.strip_prefix(root).with_context(|| format!("strip {}", path.display()))?.to_string_lossy().replace('\\', "/");
                let data = std::fs::read(&path).with_context(|| format!("read {}", path.display()))?;
                if rd.find(&rel).is_some() {
                    rd.replace(&rel, data)?;
                } else {
                    rd.add(&rel, 0o644, data)?;
                }
            }
        }
        Ok(())
    }
    walk(rd, root, root)
}

/// What a recovery image says about the build it is: the version and patch
/// levels of its own ramdisk's system and vendor partition, which are older
/// than those installed beside it whenever the phone has taken an update.
const BUILD_VERSION: [&str; 3] = ["ro.build.version.release", "ro.build.version.security_patch", "ro.vendor.build.security_patch"];

/// The size of the partition the stock image fills: all of it, as the phone
/// and a full update package hold it, which its AVB footer ends.
fn partition_size(stock: &Path) -> Result<usize> {
    let mut file = File::open(stock).with_context(|| format!("open {}", stock.display()))?;
    let size = file.metadata().with_context(|| format!("stat {}", stock.display()))?.len();
    let mut magic = [0u8; 4];
    if size >= 64 {
        file.seek(SeekFrom::Start(size - 64)).with_context(|| format!("seek in {}", stock.display()))?;
        file.read_exact(&mut magic).with_context(|| format!("read {}", stock.display()))?;
    }
    ensure!(
        &magic == b"AVBf",
        "{} does not end in an AVB footer; give the whole recovery partition, as the phone or a full update package holds it",
        stock.display()
    );
    Ok(usize::try_from(size)?)
}

/// A property file without the lines that set any of the named properties.
fn without(props: &[u8], names: &[&str]) -> Vec<u8> {
    let mut out = Vec::with_capacity(props.len());
    for line in props.split_inclusive(|b| *b == b'\n') {
        let key = line.split(|b| *b == b'=').next().unwrap_or_default();
        if !names.iter().any(|n| n.as_bytes() == key) {
            out.extend_from_slice(line);
        }
    }
    out
}
