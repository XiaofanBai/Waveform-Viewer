# Contributing to Waveform Viewer

For a bug report, include your OS, MATLAB release, viewer version, steps to reproduce and expected and observed behavior. Use the [synthetic demo](examples/README.md) whenever possible. Remove file paths, identifiers and private data before sharing screenshots or logs.

For a code change, create a branch from the current source and submit a focused pull request.
Describe the scientific question, scope, expected values, measurement
units and known failure cases. Use English for source comments and user
text. Keep signal processing separate from presentation. Preserve the
main launcher and MAT compatibility. Never commit identifiable recordings,
absolute user paths, session archives, access tokens or unapproved fixtures.

For each change run checkcode on edited MATLAB files, the tests and
the validation experiment from the README in a fresh MATLAB session.
Attach a numerical comparison, an explanation of any changes, and
screenshots for both modes when controls change. Include negative tests.
For changes to physiology, require independent reference annotations,
a predefined accuracy criterion, reviewer sign-off, a new recipe identifier
and migration notes. Preserve old outputs for comparison. An unchanged
regression baseline alone does not validate a scientific definition.

Review version metadata, user documentation, citation, notices, change
log, release file list and checksums together. Use a clean machine for
installation testing. Report sensitive issues privately to the developer
through an approved institutional channel.

## Review tooling

The MATLAB skill from Scientific Agent Skills informed the development
and testing workflow for this review. Its authors are credited for that
tooling only. Kassis T, Agarwal V, He Y, Patel D, Brueckner AM (2026).
[Scientific Agent Skills: A Library of Procedural Knowledge for Research Agents](https://doi.org/10.48550/arXiv.2609.00065).
OpenAI Codex assisted with code changes, documentation, automated test
development, local MATLAB test execution and packaging checks. No AI
service is needed for signal extraction, measurement or reporting.
The example statistics were recomputed in MATLAB from the source
recordings. The illustrative guide uses the synthetic demo.
