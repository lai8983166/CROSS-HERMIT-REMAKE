# mod-loader Specification

## Purpose
Allow players to replace supported school and battle data in separate packages, reload them from school, and resume each playthrough with the same package contents.

## Requirements

### Requirement: Reproducible data overrides
The remake SHALL apply supported data replacements in directory-name order and record their contents in remake school saves.

#### Scenario: Reload packages
- **WHEN** a player reloads valid replacements
- **THEN** the next lookup uses the last applicable file

#### Scenario: Invalid package
- **WHEN** a replacement is invalid
- **THEN** the previous configuration remains active
