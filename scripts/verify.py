import json
import struct
import plistlib
import sys
from zipfile import ZipFile


def verify(path):

    base = "Payload/Miora.app/"

    with ZipFile(path) as archive:

        names = archive.namelist()

        if archive.testzip() is not None:
            raise ValueError("Damaged archive")

        if len(names) != len(set(names)):
            raise ValueError("Duplicate archive entries")

        apps = {
            name.split("/")[1]
            for name in names
            if name.startswith("Payload/")
            and len(name.split("/")) > 1
            and name.split("/")[1].endswith(".app")
        }

        if apps != {"Miora.app"}:
            raise ValueError("Invalid application structure")

        info = plistlib.loads(
            archive.read(base + "Info.plist")
        )

        required = {

            "CFBundleShortVersionString": "1.0.1",

            "CFBundleVersion": "2",

            "CFBundleExecutable": "Miora",

            "CFBundleInfoDictionaryVersion": "6.0",

            "CFBundleIdentifier":
                "com.miora.personal.chat.b493e2",

            "CFBundlePackageType": "APPL"
        }

        for key, expected in required.items():

            value = info.get(key)

            if value != expected:

                raise ValueError(
                    f"{key}: expected {expected}, got {value!r}"
                )

        executable = base + info["CFBundleExecutable"]

        binary = archive.getinfo(executable)

        if binary.file_size < 4096:

            raise ValueError("Executable is too small")

        if not ((binary.external_attr >> 16) & 0o111):

            raise ValueError(
                "Executable permission missing"
            )

        with archive.open(executable) as stream:

            magic = stream.read(4)

        valid_magic = {

            bytes.fromhex("cffaedfe"),

            bytes.fromhex("feedfacf"),

            bytes.fromhex("cafebabe"),

            bytes.fromhex("cafebabf")
        }

        if magic not in valid_magic:

            raise ValueError("Invalid Mach-O executable")

        # ARM64 架构检查：解析 Mach-O（thin/fat）cputype，0x0100000C = arm64
        with archive.open(executable) as stream:
            head = stream.read(4096)
        cputypes = []
        if magic in (bytes.fromhex("cafebabe"), bytes.fromhex("cafebabf")):
            nfat = struct.unpack(">I", head[4:8])[0]
            off = 8
            step = 32 if magic == bytes.fromhex("cafebabf") else 20
            for _ in range(nfat):
                cputypes.append(struct.unpack(">I", head[off:off+4])[0])
                off += step
        else:
            endian = "<" if magic == bytes.fromhex("cffaedfe") else ">"
            cputypes.append(struct.unpack(endian + "I", head[4:8])[0])
        if 0x0100000C not in cputypes:
            raise ValueError(f"Not an ARM64 binary, cputypes={cputypes}")

        for name in (

            "embedded.mobileprovision",

            "_CodeSignature/CodeResources"

        ):

            if base + name in names:

                raise ValueError(
                    "Unexpected application signing files"
                )

        return {

            "status": "Archive structure verified",

            "plist": required,

            "executable_bytes": binary.file_size,

            "file_count": len(names),
            "arch": "arm64"
        }


if __name__ == "__main__":

    print(

        json.dumps(

            verify(sys.argv[1]),

            ensure_ascii=False,

            indent=2
        )
    )
