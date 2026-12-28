#!/usr/bin/env python3
from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PLUGIN = ROOT / "plugins/qindral"


class AgentInstallationTests(unittest.TestCase):
    def test_universal_skill_copies_match_byte_for_byte(self) -> None:
        public_skill = ROOT / "skills/qindral/SKILL.md"
        versioned = ROOT / "skills/qindral/v1/SKILL.md"
        packaged = PLUGIN / "skills/qindral/SKILL.md"
        self.assertTrue(public_skill.is_file())
        self.assertEqual(public_skill.read_bytes(), versioned.read_bytes())
        self.assertEqual(public_skill.read_bytes(), packaged.read_bytes())

    def test_public_skill_is_privacy_safe(self) -> None:
        patterns = (
            re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH |PGP )?PRIVATE KEY-----", re.I),
            re.compile(r"\\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}\\b"),
            re.compile(r"\\bgithub_pat_[A-Za-z0-9_]{20,}\\b"),
            re.compile(r"\\bsk-[A-Za-z0-9]{20,}\\b"),
            re.compile(r"\\bAKIA[0-9A-Z]{16}\\b"),
            re.compile(r"\\bAuthorization\\s*:\\s*Bearer\\s+[A-Za-z0-9._~+/=-]{12,}", re.I),
            re.compile(r"\\b(?:QINDRAL_)?(?:IBM_)?(?:API_KEY|TOKEN)\\s*[:=]\\s*['\\\"]?[A-Za-z0-9+/=_-]{16,}", re.I),
            re.compile(r"/Users/[A-Za-z0-9._-]+/"),
            re.compile(r"/home/[A-Za-z0-9._-]+/"),
            re.compile(r"/private/var/(?:folders|tmp)/"),
            re.compile(r"/(?:tmp|var/tmp|root)/"),
            re.compile(r"[A-Za-z]:[\\\\/]+Users[\\\\/]+[A-Za-z0-9._-]+[\\\\/]+"),
            re.compile(r"\\b(?:10\\.\\d{1,3}\\.\\d{1,3}\\.\\d{1,3}|192\\.168\\.\\d{1,3}\\.\\d{1,3}|172\\.(?:1[6-9]|2\\d|3[01])\\.\\d{1,3}\\.\\d{1,3}|169\\.254\\.\\d{1,3}\\.\\d{1,3}|127\\.\\d{1,3}\\.\d{1,3}\\.\d{1,3})\\b"),
            re.compile(r"(?i)(?:\\b(?:fc[0-9a-f]{2}|fd[0-9a-f]{2}|fe[89ab][0-9a-f]):[0-9a-f:]{2,}\\b|(?<![0-9a-f:])::1\\b)"),
            re.compile(r"github\\.com/Mitriyweb/(?:Qindral-code|Mobiusyn-Operations)", re.I),
        )
        copies = (
            ROOT / "skills/qindral/SKILL.md",
            ROOT / "skills/qindral/v1/SKILL.md",
            PLUGIN / "skills/qindral/SKILL.md",
        )
        for path in copies:
            content = path.read_text(encoding="utf-8")
            for pattern in patterns:
                with self.subTest(path=path, pattern=pattern.pattern):
                    self.assertIsNone(pattern.search(content))

    def test_minimum_cli_version_is_documented(self) -> None:
        skill = (ROOT / "skills/qindral/SKILL.md").read_text(encoding="utf-8")
        html = (ROOT / "index.html").read_text(encoding="utf-8")
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        for content in (skill, html, readme):
            self.assertIn("Qindral CLI v0.2.6 or later", content)
        self.assertIn("Agent Mode requires Qindral CLI v0.2.6 or later", html)
        self.assertIn("Agent Mode is available with Qindral CLI v0.2.6 or later", readme)
        self.assertIn("Install the macOS Universal 2 release before using the Skill", readme)

    def test_codex_portable_manifest_and_plugin_layout(self) -> None:
        manifest = json.loads((PLUGIN / "plugin.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["name"], "qindral")
        self.assertEqual(manifest["version"], "1.0.0")
        self.assertEqual(manifest["license"], "Apache-2.0")
        self.assertIn("com.openai", manifest["extensions"])
        self.assertTrue((PLUGIN / "skills").is_dir())
        self.assertTrue((PLUGIN / "skills/qindral/SKILL.md").is_file())

    def test_claude_code_plugin_manifest_and_marketplace(self) -> None:
        manifest = json.loads((PLUGIN / ".claude-plugin/plugin.json").read_text(encoding="utf-8"))
        marketplace = json.loads((ROOT / ".claude-plugin/marketplace.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["name"], "qindral")
        self.assertEqual(manifest["version"], "1.0.0")
        self.assertEqual(marketplace["name"], "qindral-marketplace")
        self.assertEqual(marketplace["owner"]["name"], "Qindral")
        self.assertEqual(len(marketplace["plugins"]), 1)
        entry = marketplace["plugins"][0]
        self.assertEqual(entry["name"], manifest["name"])
        self.assertEqual(entry["source"], "./plugins/qindral")
        self.assertTrue((PLUGIN / "skills/qindral/SKILL.md").is_file())

    def test_codex_repository_marketplace_points_to_plugin_package(self) -> None:
        marketplace = json.loads((ROOT / ".agents/plugins/marketplace.json").read_text(encoding="utf-8"))
        self.assertEqual(marketplace["name"], "qindral-marketplace")
        self.assertEqual(len(marketplace["plugins"]), 1)
        plugin = marketplace["plugins"][0]
        self.assertEqual(plugin["name"], "qindral")
        self.assertEqual(plugin["source"]["source"], "local")
        self.assertEqual(plugin["source"]["path"], "./plugins/qindral")
        self.assertEqual(plugin["policy"]["installation"], "AVAILABLE")
        self.assertEqual(plugin["policy"]["authentication"], "ON_INSTALL")

    def test_installation_instructions_match_documented_cli_syntax(self) -> None:
        html = (ROOT / "index.html").read_text(encoding="utf-8")
        universal_command = re.search(r"npx skills add Mitriyweb/Qindral --skill qindral", html)
        self.assertIsNotNone(universal_command)
        self.assertIn("/plugin install qindral --marketplace Mitriyweb/Qindral", html)
        self.assertIn("qindral-marketplace", (ROOT / ".claude-plugin/marketplace.json").read_text(encoding="utf-8"))
        self.assertIn("codex plugin marketplace add Mitriyweb/Qindral", html)
        self.assertIn("No Qindral application source code is added", html)
        self.assertIn("--global for your user-level agent directories", html)
        self.assertIn('href="skills/qindral/SKILL.md" download="qindral-SKILL.md"', html)
        self.assertIn('id="copy-skill-markdown"', html)
        self.assertIn("No terminal command, plugin installation, or setup script is required", html)
        self.assertIn("copy its complete Markdown contents", (ROOT / "README.md").read_text(encoding="utf-8"))
        for target in (
            "Claude Code",
            "Codex",
            "VS Code",
            "GitHub Copilot",
            "Cursor",
            "Windsurf",
            "Cline",
            "Roo Code",
            "OpenCode",
            "Gemini CLI",
            "Antigravity",
            "Continue",
            "Zed",
            "Trae",
        ):
            self.assertIn(target, html)


if __name__ == "__main__":
    unittest.main()
