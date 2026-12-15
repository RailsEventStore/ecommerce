# Testing and debugging live pages

## Test the boundary that can fail

Write the smallest failing test first. Extend existing tests at the affected boundaries. An HTTP assertion cannot prove that a browser applied a stream.

- **HTTP:** Exercise the UI through requests in `test/integration/`. For a frame, send the `Turbo-Frame` header and assert the matching frame on success or validation failure as appropriate. For a stream response, request `text/vnd.turbo-stream.html` and check the action, target and content. Check the initial HTML contains the target. Keep event publication, commands and direct database access out of integration tests.
- **Event to broadcast:** In an isolated `InMemoryTestCase`, wire only the relevant read model, publish the real event sequence with `event_store.publish` and check state via its facade. Use `ActionCable::TestHelper` to assert the stream, action, target and rendered value. See `test/client_orders/update_order_total_value_test.rb`. For store registration, assert no early broadcast, then delivery to store A and none to store B or a shared stream.
- **JavaScript:** Use `test/javascript/discount_streams_test.mjs` for discount ordering. Exercise late delivery, navigation to another order with the same product, and two targets at the same version. Run `node --test test/javascript/discount_streams_test.mjs` for this file. Its simulated DOM does not exercise Turbo or WebSockets.
- **Browser:** For live delivery, open independent sessions and wait for the relevant `turbo-cable-stream-source[connected]` elements before acting. Change data in one session. Verify the initiating page and an authorized observer update exactly once without reloading, and a different store or client retains its original data. Establish that observer's subscription with a positive control. Compare with a fresh GET only after checking live behavior. Wait for observable changes, never a fixed sleep. For a modal, also try invalid input, cancel and reopen.

From `apps/rails_application/`, run `bin/rails test test/integration/` first, then `make test` (Node and Rails), `make architecture` and `make archspec`. Run scoped mutation tests for changed Ruby subjects, for example `RAILS_ENV=test bundle exec mutant run 'ClientOrders::OrderHandlers::UpdateOrderTotalValue*'`. Report browser checks separately from server and Node results.

## Locate the first missing update

1. **Wrong after reload too?** Check the scoped query and the events projected by this read model. A browser patch cannot repair missing projected data.
2. **Wrong only in the requesting tab?** Inspect the request headers, response status, content type and body. For a missing frame, compare IDs and inspect `turbo:frame-missing`. For a modal that closes on error, check `turbo:submit-end` and `event.detail.success`.
3. **Missing in another tab?** Inspect the Cable subscription confirmation and WebSocket messages. If nothing arrived, compare the subscription and broadcast arguments, event wiring and timing. Check for a queued job only when the actual broadcast uses one. Do not assume ordinary `update` or `append` messages have refresh debouncing or request-ID suppression.
4. **Message arrived but nothing changed?** Inspect `turbo:before-stream-render`, the action and `targetElements` at render time. A missing target can fail silently. For discounts, compare `data-discounts-order` and `data-discounts-version` on the stream, table and target before blaming delivery.
5. **Only after navigation?** Inspect `turbo:render` and `event.detail.renderMethod`, cached snapshots, and Stimulus connect/disconnect. Check that the next action still finds its target after the first DOM change.
