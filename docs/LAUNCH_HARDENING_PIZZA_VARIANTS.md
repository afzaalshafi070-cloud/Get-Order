# Get Order launch hardening

This branch consolidates the already-tested multi-branch foundation with secure menu-size support.

- Each outlet uses its own branch session, QR secret, menu snapshot, delivery areas, rider scope and orders.
- Menu options are configurable per outlet. Existing single-price menu items remain unchanged.
- The customer submits only the item and option IDs. The server reads the option price and stores a permanent order snapshot.
- Inventory deduction consumes the server-stored recipe multiplier.
- Customer portal visual layout remains locked.

Release remains gated on the ordered hotfix and branch rollout migrations. No production database or Cloudflare deployment is changed by this branch.


Staging verification fixture is reset through `tests/integration/staging_multibranch_fixture_cleanup.sql` and `tests/integration/staging_multibranch_fixture_setup.sql` before the opt-in Auth smoke run.

The branch first-shift and later-shift menu-option copy regression is covered by the real staging Auth smoke.
