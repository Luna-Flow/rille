# Release lifecycle

This page says what each stage of rille's version history promises about
compatibility. It covers the published module `Luna-Flow/rille`, its command
line, the `rille.analysis/2` dataset and the agent skill.

## Before 0.1: fast iteration

Rille puts architectural correctness, precise semantics and fast engineering
iteration first. A release before 0.1 may break compatibility, and long-term
backward compatibility is not a design constraint.

- **0.0.5** reads datasets written by 0.0.4. The layers that decode and
  adapt 0.0.4 records stay in this release.
- **0.0.6** will drop compatibility with the 0.0.4 data format. It may remove
  the decoding and adaptation layers that exist only for it. Historical
  datasets, publications and experiment results stay in the repository as
  historical records; they are not regenerated or rewritten.

## From 0.1

Starting with 0.1, a change that removes or alters a documented behavior
comes with an explicit deprecation diagnostic, migration guidance that says
what to do instead, and a reasonable transition period before the removal.

## Stable releases

Stable releases will have a formal stability policy and long-term support
(LTS) maintenance. The support duration, the maintenance branches and the
security backport policy will be defined when rille reaches a stable release.
No support duration is promised before then.
