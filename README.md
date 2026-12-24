# Qindral

Public static website and generated product updates for Qindral.

The application source code and canonical changelog remain in the private Mitriyweb/Qindral-code repository. This public repository owns GitHub Pages and GitHub Releases; the website is published from its main branch, and the private repository does not deploy Pages.

The private repository's publishing script copies the reviewed demo report and synthetic fixture from docs/reports and docs/examples, generates whats-new/index.html from the canonical changelog, and validates local HTML links and anchors before publishing. No application source code is copied here.

## Public Agent Skill

The public website serves the installable, provider-neutral Qindral Skill at `skills/qindral/SKILL.md`, its stable versioned copy at `skills/qindral/v1/SKILL.md`, and the Agent Mode v1 response schema at `schemas/agent-response-v1.schema.json`. The Skill requires Qindral CLI v0.2.6 or later. If the latest public CLI release is older than v0.2.6, the Skill can be installed but Agent Mode will not be available until the CLI is updated. The Skill is documentation for generic agents using the ordinary Qindral CLI; it does not grant permissions or execute commands. The canonical source and privacy checks are maintained with the Qindral product documentation. Users can download `SKILL.md`, copy its complete Markdown contents, or open the raw document without running an installer or terminal command.

## Installing the Qindral Agent Skill

The public repository exposes the same provider-neutral Skill through multiple install paths:

- Universal Agent Skills CLI: npx skills add Mitriyweb/Qindral --skill qindral.
  Add --global to install to your user-level agent directories instead of the current project.
- Claude Code: /plugin install qindral --marketplace Mitriyweb/Qindral from a Claude Code session.
- Codex: add the repository marketplace with codex plugin marketplace add Mitriyweb/Qindral, then install Qindral from the Plugins directory.
- Other compatible coding agents: use the universal installer and select the detected agent targets.

The plugins/qindral folder contains the portable Codex plugin manifest, Claude Code plugin manifest, and packaged Skill. The root .agents/plugins/marketplace.json and .claude-plugin/marketplace.json expose it through the native Codex and Claude Code marketplaces. The installable Agent Skills entry point is skills/qindral/SKILL.md; the versioned public document remains at skills/qindral/v1/SKILL.md.

The Skill is instructions only. It does not bundle an MCP server, run project code, or grant permissions.

Installer references: https://github.com/vercel-labs/skills/blob/main/docs/commands.md and https://github.com/vercel-labs/skills/blob/main/docs/agents.md. These references define the universal CLI syntax and its current supported agent targets.
