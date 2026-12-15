#!/usr/bin/env python3
"""Installation locale Xcode sur un iPhone déjà associé."""

import json, os, re, subprocess, tempfile, pathlib, sys

root = pathlib.Path(__file__).resolve().parent
os.chdir(root)


def output(*args):
    return subprocess.check_output(args, text=True)


def choose(options, what):
    if not options:
        sys.exit(
            what
            + " introuvable. Vérifie Xcode > Settings > Accounts et la connexion USB."
        )
    if len(options) == 1:
        return next(iter(options))
    for n, name in enumerate(options.values(), 1):
        print(f"{n}. {name}")
    i = int(input(what + " (numéro) ? "))
    if not 1 <= i <= len(options):
        sys.exit("Choix invalide")
    return list(options)[i - 1]


def teams():
    ids = output("security", "find-identity", "-v", "-p", "codesigning")
    certs = output(
        "security", "find-certificate", "-a", "-c", "Apple Development:", "-p"
    )
    result = {}
    for pem in re.findall(
        "-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----", certs, re.S
    ):
        info = subprocess.check_output(
            [
                "openssl",
                "x509",
                "-noout",
                "-subject",
                "-fingerprint",
                "-sha1",
                "-nameopt",
                "RFC2253",
            ],
            text=True,
            input=pem,
        )
        if info.split("=")[-1].strip().replace(":", "") not in ids:
            continue
        m = re.search(r"OU=([A-Z0-9]{10})", info)
        if m:
            result[m[1]] = info.splitlines()[0].removeprefix("subject=")
    return result


def phones():
    with tempfile.TemporaryDirectory() as temp:
        file = pathlib.Path(temp) / "list.json"
        output("xcrun", "devicectl", "list", "devices", "--json-output", file)
        result = {}
        for d in json.loads(file.read_text())["result"]["devices"]:
            h = d["hardwareProperties"]
            p = d["deviceProperties"]
            if h.get("deviceType") == "iPhone" and h.get("reality") == "physical":
                result[h["udid"]] = (
                    p["name"]
                    + " · "
                    + d["connectionProperties"].get("transportType", "?")
                )
        return result


if __name__ == "__main__":
    phonesByID = phones()
    teamsByID = teams()
    if "--check" in sys.argv:
        print(*phonesByID.values(), *teamsByID.values(), sep="\n")
        sys.exit(0)
    phone = choose(phonesByID, "iPhone")
    print(phonesByID[phone])
    print(
        "Xcode va enregistrer l’identifiant de Traverse dans l’équipe choisie et signer l’app."
    )
    team = choose(teamsByID, "Équipe Apple")
    target = root / "data" / "install"
    cmd = [
        "xcodebuild",
        "-project",
        "Traverse.xcodeproj",
        "-scheme",
        "Traverse",
        "-configuration",
        "Release",
        "-destination",
        "platform=iOS,id=" + phone,
        "-derivedDataPath",
        target,
        "-allowProvisioningUpdates",
        "-allowProvisioningDeviceRegistration",
        "DEVELOPMENT_TEAM=" + team,
        "PRODUCT_BUNDLE_IDENTIFIER=com.edouardclaude.traverse." + team.lower(),
        "-quiet",
        "build",
    ]
    subprocess.run(cmd, check=True)
    app = target / "Build/Products/Release-iphoneos/Traverse.app"
    subprocess.run(
        ["xcrun", "devicectl", "device", "install", "app", "--device", phone, app],
        check=True,
    )
    subprocess.run(
        [
            "xcrun",
            "devicectl",
            "device",
            "process",
            "launch",
            "--device",
            phone,
            "com.edouardclaude.traverse." + team.lower(),
        ],
        check=True,
    )
