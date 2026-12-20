#!/usr/bin/env python3
"""校验 release APK 的版本、签名、权限与 ABI，并生成发布校验产物。"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_POLICY = ROOT / "tool" / "release_policy.json"


class VerificationError(RuntimeError):
    pass


def parse_pubspec_version(pubspec_path: Path) -> tuple[str, int]:
    text = pubspec_path.read_text(encoding="utf-8")
    match = re.search(
        r"^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)\s*$",
        text,
        re.MULTILINE,
    )
    if not match:
        raise VerificationError(f"{pubspec_path} 缺少 X.Y.Z+N 版本号")
    return match.group(1), int(match.group(2))


def sdk_roots() -> list[Path]:
    roots: list[Path] = []
    for env_name in ("ANDROID_HOME", "ANDROID_SDK_ROOT"):
        value = os.environ.get(env_name)
        if value:
            roots.append(Path(value))
    roots.extend(
        [
            Path.home() / "Android" / "Sdk",
            Path("/usr/local/lib/android/sdk"),
            Path("D:/Android/Sdk"),
        ]
    )
    unique: list[Path] = []
    seen: set[str] = set()
    for root in roots:
        key = str(root)
        if key not in seen and root.is_dir():
            seen.add(key)
            unique.append(root)
    return unique


def version_key(name: str) -> tuple[int, ...]:
    return tuple(int(part) if part.isdigit() else -1 for part in name.split("."))


def build_tool_dirs() -> list[Path]:
    dirs: list[Path] = []
    for root in sdk_roots():
        build_tools = root / "build-tools"
        if not build_tools.is_dir():
            continue
        versions = [p for p in build_tools.iterdir() if p.is_dir()]
        for version_dir in sorted(versions, key=lambda p: version_key(p.name), reverse=True):
            dirs.append(version_dir)
    return dirs


def find_aapt2() -> Path:
    names = ["aapt2.exe", "aapt2"] if os.name == "nt" else ["aapt2", "aapt2.exe"]
    for tool_dir in build_tool_dirs():
        for name in names:
            candidate = tool_dir / name
            if candidate.is_file():
                return candidate
    for name in names:
        found = shutil.which(name)
        if found:
            return Path(found)
    raise VerificationError("找不到 aapt2（请设置 ANDROID_HOME/ANDROID_SDK_ROOT 或安装 Android build-tools）")


def apksigner_command() -> list[str]:
    for tool_dir in build_tool_dirs():
        jar = tool_dir / "lib" / "apksigner.jar"
        if jar.is_file():
            java = shutil.which("java")
            if not java:
                raise VerificationError("找到 apksigner.jar 但找不到 java")
            return [java, "-jar", str(jar), "verify"]
    for name in ("apksigner.bat", "apksigner") if os.name == "nt" else ("apksigner",):
        found = shutil.which(name)
        if found:
            return [found, "verify"]
    raise VerificationError("找不到 apksigner（需要 Android build-tools 或 PATH）")


def run_tool(cmd: list[str], label: str) -> str:
    try:
        result = subprocess.run(
            cmd,
            cwd=ROOT,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
    except OSError as exc:
        raise VerificationError(f"{label} 无法启动：{exc}") from exc
    output = (result.stdout or "") + ("\n" + result.stderr if result.stderr else "")
    if result.returncode != 0:
        raise VerificationError(f"{label} 失败（退出码 {result.returncode}）：\n{output.strip()}")
    return output


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def parse_badging(output: str) -> dict[str, object]:
    package_match = re.search(
        r"^package: name='([^']+)' versionCode='([0-9]+)' versionName='([^']+)'(.*)$",
        output,
        re.MULTILINE,
    )
    if not package_match:
        raise VerificationError("无法解析 aapt2 dump badging 的 package 行")
    package_tail = package_match.group(4)
    compile_match = re.search(r"compileSdkVersion='([0-9]+)'", package_tail)
    min_match = re.search(r"^minSdkVersion:'([0-9]+)'", output, re.MULTILINE)
    target_match = re.search(r"^targetSdkVersion:'([0-9]+)'", output, re.MULTILINE)
    if not compile_match or not min_match or not target_match:
        raise VerificationError("无法解析 compileSdk/minSdk/targetSdk")
    return {
        "package": package_match.group(1),
        "versionCode": int(package_match.group(2)),
        "versionName": package_match.group(3),
        "compileSdk": int(compile_match.group(1)),
        "minSdk": int(min_match.group(1)),
        "targetSdk": int(target_match.group(1)),
    }


def verify_signature(apk: Path) -> tuple[str, dict[str, bool]]:
    output = run_tool(apksigner_command() + ["--verbose", "--print-certs", str(apk)], "apksigner verify")
    if not re.search(r"^Verifies\s*$", output, re.MULTILINE):
        raise VerificationError("apksigner 未报告 Verifies")
    schemes: dict[str, bool] = {}
    for scheme, matched in re.findall(
        r"^Verified using (v[0-9.]+) scheme.*?:\s*(true|false)\s*$",
        output,
        re.MULTILINE,
    ):
        schemes[scheme] = matched == "true"
    # apksigner 在 TTY 与管道下输出格式不同（`Signer #1` / `V2 Signer`），
    # 按行解析证书摘要并去重，兼容两种格式与后续签名方案。
    certs = sorted(
        {
            value.replace(":", "").lower()
            for value in re.findall(
                r"^(?:Signer #\d+|V[0-9.]+ Signer): certificate SHA-256 digest:\s*([0-9a-fA-F:]+)\s*$",
                output,
                re.MULTILINE,
            )
        }
    )
    if len(certs) != 1:
        raise VerificationError(f"期望恰好 1 个签名证书，实际 {len(certs)} 个")
    return certs[0], schemes


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path, help="待校验的 release APK")
    parser.add_argument("--policy", type=Path, default=DEFAULT_POLICY)
    parser.add_argument("--tag", help="可选：期望的 Git tag（例如 v3.24.1）")
    parser.add_argument("--out-dir", type=Path, help="输出 APK、.sha256 与 release-manifest.json 的目录")
    args = parser.parse_args(argv)

    apk = args.apk.resolve()
    if not apk.is_file():
        raise VerificationError(f"APK 不存在：{apk}")
    policy = json.loads(args.policy.read_text(encoding="utf-8"))
    version_name, version_code = parse_pubspec_version(ROOT / "pubspec.yaml")
    if args.tag and args.tag != f"v{version_name}":
        raise VerificationError(f"tag {args.tag} 与 pubspec 版本 {version_name} 不一致")

    aapt2 = find_aapt2()
    badging = run_tool([str(aapt2), "dump", "badging", str(apk)], "aapt2 dump badging")
    info = parse_badging(badging)
    if info["package"] != policy["package"]:
        raise VerificationError(f"包名不符：{info['package']} != {policy['package']}")
    if info["versionName"] != version_name or info["versionCode"] != version_code:
        raise VerificationError(
            f"版本不符：APK {info['versionName']}+{info['versionCode']}，pubspec {version_name}+{version_code}"
        )
    for field in ("minSdk", "targetSdk", "compileSdk"):
        expected_key = {"minSdk": "min_sdk", "targetSdk": "target_sdk", "compileSdk": "compile_sdk"}[field]
        if info[field] != policy[expected_key]:
            raise VerificationError(f"{field} 不符：{info[field]} != {policy[expected_key]}")

    permissions_output = run_tool([str(aapt2), "dump", "permissions", str(apk)], "aapt2 dump permissions")
    permissions = set(re.findall(r"^uses-permission: name='([^']+)'", permissions_output, re.MULTILINE))
    forbidden = sorted(permissions & set(policy["forbidden_permissions"]))
    if forbidden:
        raise VerificationError(f"出现禁止权限：{', '.join(forbidden)}")
    missing = sorted(set(policy["required_permissions"]) - permissions)
    if missing:
        raise VerificationError(f"缺少必需权限：{', '.join(missing)}")

    xmltree = run_tool(
        [str(aapt2), "dump", "xmltree", "--file", "AndroidManifest.xml", str(apk)],
        "aapt2 dump xmltree",
    )
    backup_match = re.search(r"allowBackup(?:\([^)]*\))?=(true|false)", xmltree)
    if not backup_match:
        raise VerificationError("AndroidManifest.xml 未显式声明 allowBackup")
    allow_backup = backup_match.group(1) == "true"
    if allow_backup != bool(policy["allow_backup"]):
        raise VerificationError(f"allowBackup={allow_backup}，策略要求 {policy['allow_backup']}")

    try:
        with zipfile.ZipFile(apk) as archive:
            names = archive.namelist()
    except zipfile.BadZipFile as exc:
        raise VerificationError(f"APK 不是合法 ZIP：{exc}") from exc
    if "AndroidManifest.xml" not in names or not any(name.endswith(".dex") for name in names):
        raise VerificationError("APK 缺少 AndroidManifest.xml 或 DEX")
    abis = sorted(
        {
            name.split("/")[1]
            for name in names
            if name.startswith("lib/") and len(name.split("/")) >= 3 and name.endswith(".so")
        }
    )
    allowed_abis = sorted(policy["allowed_abis"])
    if abis != allowed_abis:
        raise VerificationError(f"ABI 不符：APK={abis}，策略={allowed_abis}")

    signer, schemes = verify_signature(apk)
    for scheme in policy["required_signature_schemes"]:
        if not schemes.get(scheme):
            raise VerificationError(f"缺少要求的签名方案 {scheme}（实际：{schemes}）")
    if signer != policy["signer_cert_sha256"].lower():
        raise VerificationError(
            f"签名证书 SHA-256 不符：{signer} != {policy['signer_cert_sha256']}"
        )

    digest = sha256_file(apk)
    size_bytes = apk.stat().st_size
    tag = args.tag or f"v{version_name}"

    if args.out_dir:
        out_dir = args.out_dir.resolve()
        out_dir.mkdir(parents=True, exist_ok=True)
        artifact_name = f"paper-space-{version_name}.apk"
        artifact_path = out_dir / artifact_name
        if artifact_path.resolve() != apk:
            shutil.copyfile(apk, artifact_path)
        (out_dir / f"{artifact_name}.sha256").write_text(
            f"{digest}  {artifact_name}\n", encoding="utf-8", newline="\n"
        )
        manifest = {
            "schema": 1,
            "tag": tag,
            "package": info["package"],
            "versionName": info["versionName"],
            "versionCode": info["versionCode"],
            "apk": artifact_name,
            "sizeBytes": size_bytes,
            "sha256": digest,
            "signerCertSha256": signer,
            "signatureSchemes": schemes,
            "minSdk": info["minSdk"],
            "targetSdk": info["targetSdk"],
            "compileSdk": info["compileSdk"],
            "abis": abis,
            "allowBackup": allow_backup,
            "permissions": sorted(permissions),
        }
        commit = os.environ.get("GITHUB_SHA")
        if commit:
            manifest["sourceCommit"] = commit
        (out_dir / "release-manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
            newline="\n",
        )
        print(f"输出目录: {out_dir}")
        print(f"校验清单: {out_dir / 'release-manifest.json'}")

    print(f"OK: {apk.name} ({size_bytes} 字节)")

    print(f"版本: {version_name}+{version_code} / {info['package']}")
    print(f"ABI: {', '.join(abis)}; minSdk={info['minSdk']} targetSdk={info['targetSdk']} compileSdk={info['compileSdk']}")
    print(f"签名: {signer}（{', '.join(k for k, v in schemes.items() if v)}）")
    print(f"SHA-256: {digest}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except VerificationError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
