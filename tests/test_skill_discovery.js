const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");

const html = fs.readFileSync("index.html", "utf8");
const match = html.match(/<script>([\s\S]*?)<\/script>/);
assert.ok(match, "skill copy script must exist");

async function runCopyTest(buttonId, statusId, clipboardBehavior, expectedStatus) {
  let clickHandler;
  let copiedValue = null;
  const status = { textContent: "" };
  const button = {
    addEventListener(eventName, handler) {
      assert.equal(eventName, "click");
      clickHandler = handler;
    },
  };
  const context = {
    document: {
      getElementById(id) {
        if (id === buttonId) return button;
        if (id === statusId) return status;
        return null;
      },
    },
    window: { location: { href: "https://mitriyweb.github.io/Qindral/" } },
    URL,
    navigator: {
      clipboard: {
        async writeText(value) {
          if (clipboardBehavior === "reject") throw new Error("clipboard unavailable");
          copiedValue = value;
        },
      },
    },
  };

  vm.runInNewContext(match[1], context);
  assert.equal(typeof clickHandler, "function", "copy action must register");
  await clickHandler();
  assert.equal(status.textContent, expectedStatus);
  return copiedValue;
}

async function runMarkdownCopyTest(clipboardBehavior) {
  let clickHandler;
  let copiedValue = null;
  let fetchedUrl = null;
  let focused = false;
  let selected = false;
  const status = { textContent: "" };
  const markdown = fs.readFileSync("skills/qindral/SKILL.md", "utf8");
  const button = {
    addEventListener(eventName, handler) {
      assert.equal(eventName, "click");
      clickHandler = handler;
    },
  };
  const fallback = {
    hidden: true,
    value: "",
    focus() { focused = true; },
    select() { selected = true; },
  };
  const context = {
    document: {
      getElementById(id) {
        if (id === "copy-skill-markdown") return button;
        if (id === "skill-markdown-status") return status;
        if (id === "skill-markdown-fallback") return fallback;
        return null;
      },
    },
    window: { location: { href: "https://mitriyweb.github.io/Qindral/" } },
    URL,
    fetch: async (url, options) => {
      fetchedUrl = url;
      assert.equal(options.cache, "no-store");
      return { ok: true, text: async () => markdown };
    },
    navigator: {
      clipboard: {
        async writeText(value) {
          if (clipboardBehavior === "reject") throw new Error("clipboard unavailable");
          copiedValue = value;
        },
      },
    },
  };

  vm.runInNewContext(match[1], context);
  assert.equal(typeof clickHandler, "function", "full Markdown copy action must register");
  await clickHandler();
  return { status: status.textContent, copiedValue, fetchedUrl, fallback, focused, selected, markdown };
}

(async () => {
  const skillUrl = "https://mitriyweb.github.io/Qindral/skills/qindral/SKILL.md";
  const installCommand = "npx skills add Mitriyweb/Qindral --skill qindral";

  assert.equal(
    await runCopyTest("copy-skill-url", "skill-copy-status", "success", "Skill URL copied."),
    skillUrl
  );
  assert.equal(
    await runCopyTest(
      "copy-skill-url",
      "skill-copy-status",
      "reject",
      "Copy is unavailable. Select: " + skillUrl
    ),
    null
  );
  assert.equal(
    await runCopyTest(
      "copy-install-command",
      "install-copy-status",
      "success",
      "Install command copied."
    ),
    installCommand
  );
  assert.equal(
    await runCopyTest(
      "copy-install-command",
      "install-copy-status",
      "reject",
      "Copy is unavailable. Select: " + installCommand
    ),
    null
  );

  assert.match(html, /href="skills\/qindral\/SKILL\.md" download="qindral-SKILL\.md"/);
  assert.match(html, /id="copy-skill-markdown"/);
  assert.match(html, /No terminal command, plugin installation, or setup script is required/);

  const success = await runMarkdownCopyTest("success");
  assert.equal(success.fetchedUrl, skillUrl);
  assert.equal(success.copiedValue, success.markdown);
  assert.match(success.status, /^Complete SKILL\.md copied \(\d+ characters\)\.$/);
  assert.equal(success.fallback.hidden, true);

  const fallback = await runMarkdownCopyTest("reject");
  assert.equal(fallback.copiedValue, null);
  assert.equal(fallback.fallback.hidden, false);
  assert.equal(fallback.fallback.value, fallback.markdown);
  assert.equal(fallback.focused, true);
  assert.equal(fallback.selected, true);
  assert.match(fallback.status, /press Cmd\+C or Ctrl\+C/);

  process.stdout.write("Skill URL, install command, full Markdown copy, download link, and manual fallback tests passed.\n");
})().catch((error) => {
  process.stderr.write(error.stack + "\n");
  process.exitCode = 1;
});
