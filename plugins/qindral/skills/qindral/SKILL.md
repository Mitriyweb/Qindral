---
name: qindral
version: 1.0.0
description: Evidence-backed cryptographic inventory and post-quantum readiness analysis through Qindral's local CLI.
agent_mode_schema: "1.0"
---

# Qindral Skill

## What Qindral Does

Qindral is a local-first command-line tool for inventorying cryptographic API and dependency signals, reviewing quantum-risk context, and identifying post-quantum readiness indicators. It produces evidence-backed findings with confidence, signal type, limitations, and recommendations.

Qindral is a conservative inventory tool, not a proof of runtime cryptographic behavior, a compliance certification, or an autonomous remediation agent. The supported release target is macOS Universal 2.

## When to Use Qindral

Use Qindral when a user asks to:
- inventory cryptographic dependencies or source references in a local project;
- review evidence and limitations for detected cryptographic signals;
- understand post-quantum migration indicators;
- inspect the installed Qindral version or report schema;
- run the deterministic offline Bell-state teaching example;
- explicitly discover available IBM Quantum backends for a configured instance.

Do not use Qindral as a substitute for a full semantic code audit, runtime instrumentation, penetration test, cryptographic validation, or compliance assessment. Do not claim that a dependency declaration proves algorithm use or that a source pattern proves a live cryptographic operation.

## Prerequisites

- Install Qindral CLI v0.2.6 or later from the official signed macOS release on the [Qindral website](https://mitriyweb.github.io/Qindral/). Earlier releases do not include this Agent Mode contract.
- Confirm that qindral --version reports v0.2.6 or later.
- Scanning is local and read-only. The scanner does not execute project code, scripts, build systems, package hooks, or binaries.
- Agent Mode is an explicit CLI presentation mode. Human Mode remains the default.

## Selecting Agent Mode

Use `--mode agent` before or after a supported command:

```sh
qindral --mode agent version
qindral version --mode agent
qindral --mode agent scan ./project
qindral --mode agent quantum simulate bell-state
```

Agent Mode emits exactly one UTF-8 JSON object followed by a newline on stdout. It does not emit banners, progress bars, ANSI styling, or explanatory prose on stdout. Diagnostics, if any, belong on stderr.

Without `--mode agent`, Qindral preserves its normal human-readable output.

## Supported Operations

### Scan a local project

```sh
qindral --mode agent scan ./project
```

The response operation is `scan.run`. Its `data` object contains:
- `report`: the versioned Qindral scan report and findings;
- `skipped`: safely represented skipped entries and reason codes;
- `skipped_count`: number of skipped entries;
- `artifact_written`: whether an explicit output file was written;
- `artifact_format`: selected report format.

If some entries are skipped, the envelope status is `partial`, at least one warning is present, and the process exits with code 3. Unknown information stays unknown; do not treat skipped entries as clean results.

To write a separate report artifact while keeping stdout machine-readable:

```sh
qindral --mode agent scan ./project --format json --output ./qindral-report.json
```

The requested artifact is written to the selected file. The Agent Mode envelope remains on stdout.

### Read version metadata

```sh
qindral --mode agent version
qindral --mode agent --version
```

The response operation is `version.get`. Data contains the package version, report schema version, ruleset version, and host operating system and architecture.

### Run the offline Bell-state example

```sh
qindral --mode agent quantum simulate bell-state
```

The response operation is `quantum.simulate.bell_state`. This is a deterministic ideal noiseless two-qubit statevector example. It does not sample hardware shots, contact a quantum processor, or require IBM credentials.

### Explicitly discover IBM Quantum backends

```sh
qindral --mode agent quantum ibm backends
```

The response operation is `quantum.ibm.backends.list`. This is an explicit, read-only remote operation. It reads these environment variables only after this command is selected:
- `QINDRAL_IBM_QUANTUM_API_KEY`: IBM Cloud API key;
- `QINDRAL_IBM_QUANTUM_INSTANCE_CRN`: Quantum Compute service-instance CRN.

A user must provision the IBM instance, credentials, and required `quantum-computing.device.read` permission. Ask for explicit user intent before initiating the remote operation. Do not request that secrets be pasted into chat, place credentials in project files, or print their values. Qindral keeps credentials in process memory and sanitizes provider errors.

Backend discovery does not submit jobs, consume QPU time, or enable QPU job submission. QPU submission is not part of this Skill.

### Unsupported operations

Agent Mode does not currently support update or installation commands. Requests such as:

```sh
qindral --mode agent update --check
```

return an `unsupported_operation` error before contacting release services or invoking an installer. Use Human Mode for the existing user-controlled update workflow.

## Response Contract

Every non-streaming Agent Mode response follows JSON Schema v1:
- [Agent Response JSON Schema 1.0](https://mitriyweb.github.io/Qindral/schemas/agent-response-v1.schema.json)

The required envelope fields are:
- `schema_version`: `"1.0"`;
- `mode`: `"agent"`;
- `request_id`: per-invocation correlation identifier;
- `operation`: stable operation identifier;
- `status`: `success`, `partial`, or `error`;
- `timestamp`: RFC 3339 UTC timestamp;
- `data`: operation-specific object or null;
- `error`: stable error object or null;
- `warnings`: array, empty when there are no warnings.

For `success`, data is an object and error is null. For `partial`, useful data is returned, unavailable values remain null, and at least one warning explains the limitation. For `error`, data is null and error contains a stable code, safe message, and retryable boolean.

### Error Codes and Exit Codes

| Exit code | Error code / meaning |
|---:|---|
| 0 | Success |
| 3 | Partial result; inspect warnings and skipped entries |
| 64 | `invalid_argument` or `unsupported_operation` |
| 65 | `invalid_data` |
| 66 | `not_found` |
| 69 | `unavailable` |
| 70 | `internal_error` |
| 75 | `timeout`, `rate_limited`, or `temporary_failure` |
| 77 | `unauthorized` or `forbidden` |
| 78 | `conflict` |
| 130 | `cancelled` |

Do not infer success from process output alone. Check both the exit code and envelope status. Retry only when the error's `retryable` field is true and the operation is safe to retry.

## Unknown Data and Evidence Semantics

- Preserve JSON null as unknown; never coerce it to zero, an empty string, false, or an inferred value.
- A dependency signal means a package declaration was detected, not that the algorithm is used.
- An API-reference signal is not proof of runtime use.
- Binary metadata, imports, symbols, and strings are indicators, not proof of cryptographic execution.
- Review finding evidence, confidence, signal kind, and limitations before drawing conclusions.
- A partial scan is not a clean scan.

## Safe-Use Boundaries

- Scan only directories the user has asked you to inspect and is authorized to access.
- Do not execute code from scanned projects or ask Qindral to run build tools, package hooks, or binaries.
- Do not upload source files, scan findings, reports, or credentials to a remote service.
- Do not initiate IBM backend discovery unless the user explicitly requests it.
- Do not store credentials in shell history, source control, reports, or Skill content.
- Do not run installation or update operations from Agent Mode.
- Do not claim that Qindral autonomously fixes code, grants permissions, submits quantum jobs, or performs a compliance certification.
- Keep the user in control of all network access, installation, release, and publication actions.

## Compatibility

Within schema major version 1, consumers should ignore unknown optional fields and must branch on `schema_version`, `status`, and `operation`. Breaking changes to required fields, types, or status semantics require a new major schema version.

The Skill is provider-neutral documentation. MCP is optional and is not required to use Qindral. Any compatible agent can use the documented CLI and parse the JSON response directly.

## Public Resources

- [Qindral website](https://mitriyweb.github.io/Qindral/)
- [Qindral releases](https://github.com/Mitriyweb/Qindral/releases)
- [Agent Response JSON Schema v1](https://mitriyweb.github.io/Qindral/schemas/agent-response-v1.schema.json)
