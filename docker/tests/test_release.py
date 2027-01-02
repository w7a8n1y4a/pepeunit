"""Lifecycle/API integration checks; no Docker daemon or GitLab account required."""
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import subprocess
import tempfile
import threading
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]
VERSION = "1.8.1"
COMMIT = "a" * 40
NEXT_COMMIT = "b" * 40
FILES = {
    "linux": [f"pepeunit-{VERSION}-linux-amd64.tar.gz"],
    "android": [f"pepeunit-{VERSION}-android-arm64-v8a.apk"],
}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def respond(self, code, body):
        if not isinstance(body, bytes):
            body = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def package_file(self):
        version, name = self.path.rsplit("/", 2)[-2:]
        return self.server.state["files"].setdefault(version, {}), name

    def release_link(self, payload, link_id):
        link = dict(payload, id=link_id)
        if path := link.pop("direct_asset_path", None):
            link["direct_asset_url"] = f"https://gitlab.example/project/-/releases/{VERSION}/downloads{path}"
        return link

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        state = self.server.state
        if state["deny"]:
            self.respond(403, {"message": "forbidden"})
        elif "/packages/generic/" in self.path:
            files, name = self.package_file()
            self.respond(200, files[name]) if name in files else self.respond(404, {})
        elif "/repository/tags/" in self.path:
            self.respond(200, {"commit": {"id": state["tag_commit"]}})
        elif "/assets/links" in self.path:
            self.respond(200, state["links"])
        else:
            self.respond(200, {}) if state["exists"] else self.respond(404, {})

    def do_PUT(self):
        state = self.server.state
        content = self.rfile.read(int(self.headers["Content-Length"]))
        if "/packages/generic/" in self.path:
            files, name = self.package_file()
            state["uploads"].append(name)
            files[name] = content
            self.respond(201, {})
        elif "/assets/links/" in self.path:
            link_id = int(self.path.rsplit("/", 1)[1])
            link = next(link for link in state["links"] if link["id"] == link_id)
            link.update(self.release_link(json.loads(content), link_id))
            state["link_updates"] += 1
            self.respond(200, link)
        else:
            state["metadata"] = json.loads(content)
            self.respond(200, {})

    def do_POST(self):
        state = self.server.state
        content = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if "/assets/links" in self.path:
            link_id = max((link["id"] for link in state["links"]), default=0) + 1
            link = self.release_link(content, link_id)
            state["links"].append(link)
            self.respond(201, link)
        elif state["exists"]:
            self.respond(409, {"message": "Release already exists"})
        else:
            state["creates"] += 1
            state["exists"] = True
            state["metadata"] = content
            state["links"] = [self.release_link(link, i + 1) for i, link in enumerate(content["assets"]["links"])]
            self.respond(201, content)


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.state = {
            "files": {}, "uploads": [], "links": [], "link_updates": 0,
            "creates": 0, "exists": False, "deny": False, "tag_commit": COMMIT,
        }
        self.server.state = self.state
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.environment = patch.dict(os.environ, {
            "CI_API_V4_URL": f"http://127.0.0.1:{self.server.server_port}/api/v4",
            "CI_PROJECT_ID": "212", "CI_COMMIT_TAG": VERSION, "CI_ACCESS_TOKEN": "test-token",
            "CI_COMMIT_SHA": COMMIT,
            "HUB_IMAGE": "example/client", "CI_JOB_ID": "987654321",
            "CI_PROJECT_DIR": str(ROOT), "CI_PIPELINE_IID": "42",
        })
        self.environment.start()

    def tearDown(self):
        self.environment.stop()
        self.server.shutdown()
        self.server.server_close()
        self.thread.join()

    def publish(self, *args, success=True):
        result = subprocess.run(["bash", str(ROOT / "docker/publish-release.sh"), *args],
                                capture_output=True, text=True)
        if success:
            self.assertEqual(result.returncode, 0, result.stderr)
        else:
            self.assertNotEqual(result.returncode, 0)
        return result

    def package_files(self, commit=COMMIT):
        version = f"{VERSION}-{commit}" if commit else VERSION
        return self.state["files"].setdefault(version, {})

    def seed(self, commit=COMMIT):
        files = self.package_files(commit)
        for group in FILES.values():
            for name in group:
                files[name] = f"{name} built at {commit}".encode()

    def test_release_retry_keeps_packages_and_links(self):
        self.seed()
        self.publish()
        self.publish()
        self.assertEqual(self.state["creates"], 1)
        self.assertEqual(self.state["uploads"], ["SHA256SUMS"])
        self.assertEqual(len(self.state["links"]), 3)
        self.assertEqual(self.state["link_updates"], 0)
        for link in self.state["links"]:
            self.assertIn(f"/packages/generic/pepeunit-client/{VERSION}-{COMMIT}/", link["url"])
            self.assertTrue(link["direct_asset_url"].endswith(f"/downloads/{link['name']}"))
            self.assertEqual(link["link_type"], "package")
        files = self.package_files()
        for line in files["SHA256SUMS"].decode().splitlines():
            digest, name = line.split("  ")
            self.assertEqual(digest, hashlib.sha256(files[name]).hexdigest())

    def test_partial_release_repairs_links(self):
        self.seed()
        self.state["exists"] = True
        self.state["links"] = [{"id": 12, "name": FILES["linux"][0], "url": "https://old.example/file"}]
        self.publish()
        self.assertEqual(len(self.state["links"]), 3)
        self.assertEqual(self.state["links"][0]["id"], 12)
        package_url = f"{os.environ['CI_API_V4_URL']}/projects/212/packages/generic/pepeunit-client/{VERSION}-{COMMIT}/"
        self.assertTrue(all(link["url"].startswith(package_url) for link in self.state["links"]))

    def test_recreated_tag_requires_new_packages_and_repoints_release(self):
        self.seed(commit=None)
        self.seed()
        self.publish()
        original_links = [dict(link) for link in self.state["links"]]
        self.state["tag_commit"] = NEXT_COMMIT

        stale = self.publish(success=False)
        self.assertIn("no longer points to pipeline commit", stale.stderr)
        self.assertEqual(self.state["links"], original_links)

        with patch.dict(os.environ, {"CI_COMMIT_SHA": NEXT_COMMIT}):
            for platform in FILES:
                missing = self.publish("--check", platform, success=False)
                self.assertEqual(missing.returncode, 3)
            self.assertIn("Package unavailable", self.publish(success=False).stderr)
            for platform in FILES:
                rebuilt, calls = self.run_lifecycle(platform)
                self.assertEqual(rebuilt.returncode, 0, rebuilt.stderr)
                self.assertEqual(calls[0][0], "build")
                retry, calls = self.run_lifecycle(platform)
                self.assertEqual(retry.returncode, 0, retry.stderr)
                self.assertIn(f"commit {NEXT_COMMIT}", retry.stdout)
                self.assertEqual(calls, [])
            self.publish()

        self.assertEqual(self.state["creates"], 1)
        self.assertEqual(self.state["link_updates"], 3)
        self.assertIn(NEXT_COMMIT, self.state["metadata"]["description"])
        self.assertTrue(all(f"/{VERSION}-{NEXT_COMMIT}/" in link["url"] for link in self.state["links"]))
        self.assertEqual(self.package_files().keys(), self.package_files(NEXT_COMMIT).keys())
        self.assertNotEqual(self.package_files()["SHA256SUMS"], self.package_files(NEXT_COMMIT)["SHA256SUMS"])

    def test_missing_platform_prevents_release(self):
        self.seed()
        del self.package_files()[FILES["android"][0]]
        result = self.publish(success=False)
        self.assertIn("Package unavailable", result.stderr)
        self.assertEqual(self.state["creates"], 0)
        self.assertEqual(self.state["uploads"], [])

    def test_checksum_conflict_prevents_release(self):
        self.seed()
        self.package_files()["SHA256SUMS"] = b"old checksums"
        result = self.publish(success=False)
        self.assertIn("conflicts", result.stderr)
        self.assertEqual(self.state["creates"], 0)

    def test_retry_upload_preserves_existing_bytes(self):
        name = FILES["linux"][0]
        self.package_files()[name] = b"first build"
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            (directory / name).write_bytes(b"non-reproducible rebuild")
            self.publish("--upload", "linux", "--directory", str(directory))
        self.assertEqual(self.package_files()[name], b"first build")
        self.assertEqual(self.state["uploads"], [])

    def test_auth_error_is_not_treated_as_missing(self):
        self.state["deny"] = True
        result = self.publish("--check", "linux", success=False)
        self.assertEqual(result.returncode, 1)
        self.assertIn("HTTP 403", result.stderr)
        self.assertEqual(self.state["uploads"], [])

    def run_lifecycle(self, target, fail=False):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            fake = directory / "docker"
            fake.write_text('''#!/usr/bin/env python3
import json, os, pathlib, sys
args = sys.argv[1:]
logfile = pathlib.Path(os.environ['DOCKER_LOG'])
with logfile.open('a') as log:
    log.write(json.dumps(args) + '\\n')
image = logfile.with_suffix('.image')
container = logfile.with_suffix('.container')
if args[0] == 'build':
    assert os.environ.get('DOCKER_BUILDKIT') == '0'
    assert args[1:3] == ['--platform', 'linux/amd64']
    image.touch()
elif args[0] == 'create':
    container.touch()
    if args[-1] == 'android':
        mount = args[args.index('--mount') + 1]
        assert mount.endswith(',target=/run/signing,readonly')
        signing = pathlib.Path(mount.split(',')[1].removeprefix('source='))
        assert (signing / 'keystore').read_bytes() == b'keystore'
        assert (signing / 'store-password').read_text() == 'test-store-password'
        assert (signing / 'key-password').read_text() == 'test-key-password'
        assert (signing / 'key-alias').read_text() == 'test-key-alias'
elif args[0] == 'start' and os.environ.get('FAIL_BUILD') == '1':
    sys.exit(7)
elif args[0] == 'cp':
    out = pathlib.Path(args[-1])
    (out / os.environ['ARTIFACT']).write_bytes(b'package')
elif args[0] == 'ps' and container.exists():
    print('container-id')
elif args[0] == 'rm':
    container.unlink()
elif args[:2] == ['image', 'ls'] and image.exists():
    print('image-id')
elif args[:2] == ['image', 'rm']:
    image.unlink()
''')
            fake.chmod(0o755)
            log = directory / "docker.log"
            environment = dict(os.environ, DOCKER=str(fake), DOCKER_LOG=str(log),
                               FAIL_BUILD="1" if fail else "0", ARTIFACT=FILES[target][0],
                               ANDROID_KEYSTORE_FILE="", ANDROID_KEYSTORE_BASE64="a2V5c3RvcmU=",
                               ANDROID_KEYSTORE_PASSWORD="test-store-password",
                               ANDROID_KEY_PASSWORD="test-key-password", ANDROID_KEY_ALIAS="test-key-alias")
            result = subprocess.run(["bash", str(ROOT / "docker/release-ci.sh"), target],
                                    env=environment, capture_output=True, text=True)
            subprocess.run(["bash", str(ROOT / "docker/release-ci.sh"), "cleanup"],
                           env=environment, check=True, capture_output=True, text=True)
            self.assertFalse(log.with_suffix(".container").exists())
            self.assertFalse(log.with_suffix(".image").exists())
            calls = [json.loads(line) for line in log.read_text().splitlines()] if log.exists() else []
        self.assertFalse((ROOT / "build/release-ci-987654321").exists(), result.stderr)
        return result, calls

    def test_linux_success_exports_and_uploads(self):
        result, calls = self.run_lifecycle("linux")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([call[0] for call in calls[:4]], ["build", "create", "start", "cp"])
        self.assertEqual(self.state["uploads"], FILES["linux"])

    def test_failed_packaging_cleans_container_without_upload(self):
        result, calls = self.run_lifecycle("linux", fail=True)
        self.assertEqual(result.returncode, 7, result.stderr)
        self.assertNotIn("cp", [call[0] for call in calls])
        self.assertEqual(self.state["uploads"], [])

    def test_android_build_mounts_signing_files(self):
        result, calls = self.run_lifecycle("android")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("test-store-password", json.dumps(calls))
        self.assertNotIn("test-key-password", json.dumps(calls))
        self.assertEqual(self.state["uploads"], FILES["android"])


class FlutterInstallTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.directory = Path(temp.name)
        self.destination = self.directory / "flutter"
        git = self.directory / "git"
        git.write_text('''#!/usr/bin/env bash
set -eu
echo "$*" >> calls
mkdir "${!#}"
if [[ ! -f retry-ok || $(wc -l < calls) -eq 1 ]]; then
    touch "${!#}/partial"
    exit 128
fi
touch "${!#}/complete"
''')
        git.chmod(0o755)
        sleep = self.directory / "sleep"
        sleep.write_text("#!/bin/sh\nexit 0\n")
        sleep.chmod(0o755)

    def install(self):
        result = subprocess.run(
            ["bash", ROOT / "docker/install-flutter.sh", "test-tag", self.destination],
            cwd=self.directory, capture_output=True, text=True, timeout=10,
            env=dict(os.environ, PATH=f"{self.directory}:{os.environ['PATH']}", TMPDIR=str(self.directory)),
        )
        calls = (self.directory / "calls").read_text().splitlines()
        for call in calls:
            self.assertIn("--branch test-tag", call)
            self.assertFalse(Path(call.split()[-1]).exists())
        return result, calls

    def test_retry_installs_only_the_complete_clone(self):
        (self.directory / "retry-ok").touch()
        result, calls = self.install()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(calls), 2)
        self.assertEqual(list(self.destination.iterdir()), [self.destination / "complete"])

    def test_failed_clones_leave_no_sdk_and_keep_git_exit_code(self):
        result, calls = self.install()
        self.assertEqual(result.returncode, 128)
        self.assertEqual(len(calls), 3)
        self.assertFalse(self.destination.exists())


class WebBuildTests(unittest.TestCase):
    def test_build_ignores_runtime_instance_url(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            fake = directory / "docker"
            log = directory / "build-args"
            fake.write_text(
                '#!/bin/sh\n'
                'if [ "$1" = build ]; then printf "%s\\n" "$@" > "$DOCKER_LOG"; fi\n'
            )
            fake.chmod(0o755)
            environment = dict(
                os.environ,
                DOCKER=str(fake),
                DOCKER_LOG=str(log),
                INSTANCE_URL="https://fixture.example/api/v1/instance",
                RELEASE_DIR=str(directory / "output"),
            )
            result = subprocess.run(
                ["bash", str(ROOT / "docker/build-release.sh"), "web", str(directory / "workspace")],
                env=environment,
                capture_output=True,
                text=True,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            arguments = log.read_text().splitlines()
            self.assertEqual(arguments[0], "build")
            self.assertFalse(any("INSTANCE_URL" in argument for argument in arguments), arguments)


if __name__ == "__main__":
    unittest.main()
