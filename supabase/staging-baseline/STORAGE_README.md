# Get Order Storage configuration for staging

This migration recreates production bucket settings and the 16 Storage RLS policy definitions in the isolated staging project.

- Four public image buckets: menu-photos, payment-qr, restaurant-logos, rider-photos.
- 10 MiB maximum per object.
- MIME allow-list: image/jpeg, image/png, image/webp, image/gif.
- No object metadata or uploaded binary files are copied from production.
- Preserve production customer/rider view behavior in staging without copying any customer photos or payment QR images.
- Apply only to the isolated staging project `tycwwuzagdrfuidhbrqg`.
