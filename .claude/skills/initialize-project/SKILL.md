---
name: initialize-project
description: Inspect Anchor's real repository and establish a verified engineering baseline. Use when onboarding Claude to the project or when architecture documentation is stale.
---

# Initialize Anchor engineering context

This workflow is read-only with respect to application source. It may create or update engineering documentation only after presenting its findings and obtaining user approval.

## Inspect

1. Read `README.md`, `project.yml`, and the Xcode project configuration.
2. Identify app entry point, targets, schemes, deployment target, Swift version, packages, capabilities, and entitlements.
3. Inventory source files and tests.
4. Identify SwiftData `@Model` types, relationships, delete rules, container setup, and migration configuration.
5. Map navigation, major views, state ownership, services, and utilities.
6. Trace first-launch onboarding, seed data, Today checklist, streaks, gym assignment, late-night behavior, and periodic tasks where implemented.
7. Search for network clients, analytics, notifications, background tasks, location, and third-party SDKs to verify the local-only boundary.
8. Run only safe, non-destructive inspection commands.

## Report

Produce:
- Repository facts and build/test instructions.
- Component inventory with source references.
- Persistence inventory and migration risks.
- Verified data-flow summaries.
- Architecture uncertainties and discrepancies against README.
- Proposed updates to `engineering/architecture/`.

Label each statement Verified, Documented, Proposed, or Unknown.

## Approval

Show the report and proposed documentation changes. Do not modify application source, reset data, change project settings, or add dependencies. Ask for approval before writing the verified baseline docs.
