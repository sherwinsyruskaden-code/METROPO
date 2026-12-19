# ADR-0004: Modular monolithic architecture

- Status: Accepted (revisable — see Consequences)
- Date: 2026-12-19

## Context
A single student developer on a 16 GB laptop; extra services add overhead, setup and failure modes.

## Decision
One repository and one logical application, divided into modules with explicit boundaries (simulation, interface, environment, agents, training, evaluation). No microservices.

## Alternatives considered
- Microservices: unneeded complexity and resource cost.
- Multi-repo: coordination overhead for a small project.
- Unstructured single codebase: faster at first, becomes tangled.

## Advantages
Simple to develop, run, debug and version; low resource use; boundaries still allow later extraction.

## Disadvantages
Needs discipline to keep modules decoupled; no independent scaling.

## Consequences
Boundaries are enforced by directory layout, the interface spec and review rules in CLAUDE.md. Extraction into services is possible later but is not planned.
