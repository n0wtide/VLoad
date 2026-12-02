-- Upgrade only the previous Slice 2 seed radii, once per database.
UPDATE gyms SET geofence_radius_m = 300
WHERE id = 'upper-sz-baoan' AND geofence_radius_m = 200;

UPDATE gyms SET geofence_radius_m = 400
WHERE id = 'upper-sz-longhua' AND geofence_radius_m = 300;
