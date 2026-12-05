# Change and Dependency Intelligence

**Status:** Design specification — no graph tooling assumed installed

## Graph types to maintain

1. **Structural graph:** targets, folders, files, types, and ownership.
2. **Dependency graph:** imports, type references, protocol conformance, inheritance, and module dependencies.
3. **Call/reference graph:** symbol-level calls and references where reliable tooling can resolve them.
4. **Persistence graph:** SwiftData models, relationships, fetch/write sites, and migration dependencies.
5. **Change graph:** Git co-change relationships between files over a configurable history window.
6. **Decision graph:** ADR ↔ module/type/file ↔ feature/task links.

## Evidence and confidence

Every edge should include:
- Relationship type.
- Source evidence (file/symbol/line or Git commits).
- Extraction method.
- Confidence: exact / inferred / heuristic.
- Last indexed revision.

Do not present Git co-change as a runtime dependency. Do not treat textual search matches as compiler-resolved references.

## Suggested local-first implementation path

1. Begin with repository inventory and Swift compiler/Xcode project metadata.
2. Use SwiftSyntax or SourceKit-based indexing for Swift declarations and syntax.
3. Use compiler/SourceKit symbol information where accurate cross-file references are needed; syntax parsing alone is not semantic resolution.
4. Extract SwiftData models and relationships from source, then verify against runtime container/schema configuration.
5. Derive co-change edges from local Git history.
6. Store indexes locally (for example, SQLite/JSON) and expose read-only queries to Claude through a local MCP server only if useful.
7. Regenerate indexes after relevant source changes; keep generated artifacts out of manual editing.

## Change impact report

For a proposed change, show:
- Direct references and dependencies.
- Indirect downstream paths, with path evidence.
- Persistence and migration implications.
- Historically co-changing files (heuristic).
- Tests and validation targets.
- ADRs governing affected areas.
- Unknown or unindexed areas.

Start simple. Do not introduce Neo4j or a large graph service unless measured query complexity justifies it.
