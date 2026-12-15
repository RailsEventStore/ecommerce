---
name: hotwire
description: Plans, implements, tests and debugs Hotwire UI in the Rails apps. Use for in-place forms, live updates, stale or missing page changes, Turbo Drive, Frames, Streams, morphing, Action Cable and Stimulus. Skip domain or projection changes with no UI interaction.
---

# Hotwire in an event-sourced Rails app

Start with the page after a fresh GET. A live update must show the same projected data to the same audience, without losing unrelated input. Identify the initiating browser, other viewers who should see the change, and one viewer who must not. Examples and commands below are relative to `apps/rails_application/`; check the target app's own rendering and test setup elsewhere.

Read [Testing and debugging](reference/testing-and-debugging.md) before writing a regression test or tracing a broken interaction. For a bug, find the first difference between the live page and a fresh GET before changing how the page updates.

## Choose the smallest update that fits

- Start with an HTML redirect and Turbo Drive for navigation. For a refresh of the same URL, consider morphing when the whole page can be rebuilt from the projection. Check the layout's refresh settings and verify focus, unsaved input and scroll before replacing targeted updates.
- Use a Turbo Frame for one independently navigable region. The request's `Turbo-Frame` header and the response's frame ID must agree. For a modal, render validation errors inside the frame with HTTP 422 and close only on success. See `app/views/time_promotions/new.html.erb` and `app/javascript/controllers/turbo_modal_controller.js` for the submit hook.
- Use a Turbo Stream response for a targeted change in the requesting browser, such as appending an unsaved row in `app/controllers/product/future_price_controller.rb`. Use `update` to retain the target element and `replace` to swap it. Keep the target ID available for the next update.
- Use an Action Cable broadcast when other open pages need the change. Decide how the initiating page updates too. A response and a broadcast can both reach it; avoid appending the same row twice. An empty success response alone changes no page content.
- Keep Stimulus responsible for browser behavior such as closing a dialog. Handle reconnects after DOM changes and clean up listeners on disconnect. Prices, eligibility and order transitions belong in the domain.

## Connect the projection to the page

1. Follow the request through the controller's command, the resulting event and the read model subscription. Keep Turbo out of domains and process managers. For live data, let the read model's event handler update its projection and invoke the broadcaster. Avoid Active Record broadcast callbacks that fire on intermediate saves.
2. Derive the stream audience from the same store, client or order boundary as the page query. Check access before emitting `turbo_stream_from`. Match the stream name on both ends. A DOM target or a JavaScript filter cannot restrict who receives the message.
3. If ownership arrives in a later event, wait for it. For example, `Pricing::TimePromotionCreated` supplies promotion details; `Stores::TimePromotionRegistered` supplies the store. A store-specific list needs a store-specific stream after registration. A shared `time_promotions` stream would bypass the GET filter.
4. Render from this read model's projected state. Project missing data from events rather than loading aggregates, replaying streams or querying another read model. In the main app, reuse an Arbre renderer for initial and live read model markup, as in `app/read_models/client_orders/rendering/free_product_saving.rb`. Keep user input escaped. Check both Arbre and ERB for target IDs.
5. Preserve existing ordering guarantees. `Orders` and `ClientOrders` have distinct streams. For discounts, `app/javascript/discount_streams.js` checks the order and version **per target at render time**. Several fields share a version. A page-wide last-seen version would drop valid updates to sibling fields.

Adapted from Radan Skorić's [Hotwire Architecture](https://book.masterhotwire.com/skills/hotwire-architecture), [Hotwire Implementation](https://book.masterhotwire.com/skills/hotwire-implementation) and [Hotwire Debugger](https://book.masterhotwire.com/skills/hotwire-debugger) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). The decision rules and checks are tailored to Rails Event Store, Arbre and this project's tests.
