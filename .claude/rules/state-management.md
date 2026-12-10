# State Management Rule

- Always use Jotai for state management in this project.
- Prefer Jotai atoms and Provider patterns when state must be shared across components.
- Do not introduce React Context, Redux, Zustand, MobX, or other state-management libraries/patterns for app state unless the user explicitly requests a non-Jotai approach.
