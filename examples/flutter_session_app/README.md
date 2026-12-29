# flutter_session_app

Minimal Flutter example demonstrating nested `CircuitProvider` scopes (`global` → `session`), callback-based `wires`, `TriggerWire` actions, leaf `CircuitBuilder` reads, automatic session teardown on logout/user switch, and widget tests with native `overrides` and `onDisposing`.

No platform runner directories (`android/`, `ios/`, etc.) are included so the package stays lightweight inside the monorepo.

## Test

```bash
cd examples/flutter_session_app
flutter test
```
