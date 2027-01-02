# dart_http_api

A pure `dart:io` multi-environment REST API server showcasing `circuitry` parallel topological waves, enum-tagged services, action triggers, JSON introspection, and reverse-wave shutdown.

## Topological Waves

- **Wave 0 (roots)**: `ApiConfig` (tagged by `Environment`), `Clock`, `Logger`
- **Wave 1 (parallel `AsyncWire`s)**: `UserStore#primary`, `UserStore#readReplica`, `CacheClient`
- **Wave 2**: `OrderRepository`, `GetHealthAction` (`TriggerWire`)
- **Wave 3**: `CreateOrderAction` (`TriggerWire`)
- **Wave 4**: `ApiRouter`
- **Wave 5**: `ApiServer` (bound `HttpServer`)

On `circuit.dispose()`, teardown runs in reverse wave order: `ApiServer` closes before `OrderRepository`, which closes before `UserStore#primary`, `UserStore#readReplica`, and `CacheClient`, which close before `Logger`.

## Endpoints

| Method | Path | Behavior |
| --- | --- | --- |
| `GET` | `/health` | Runs `GetHealthAction` with a live introspection snapshot |
| `GET` | `/users` | Reads users from `UserStore#readReplica` |
| `GET` | `/orders` | Lists orders alongside the cached order count |
| `POST` | `/orders` | Validates user on `UserStore#primary` and creates an order via `CreateOrderAction` |
| `GET` | `/graph` | Returns `circuit.inspect().toJson()` |

## Commands

Run from `examples/dart_http_api`:

```bash
# Start server on 127.0.0.1:8080 (dev)
dart run bin/server.dart

# Choose environment and port
dart run bin/server.dart --env prod --port 9090

# Run integration tests (loopback port 0)
dart test
```
