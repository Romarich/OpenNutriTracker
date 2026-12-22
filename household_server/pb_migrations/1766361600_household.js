/// <reference path="../pb_data/types.d.ts" />

// Collections of the household sync server. Every API rule stays null: only
// a superuser reaches the collections directly, phones go through the
// /api/household routes in pb_hooks/household.pb.js.
migrate(
  (app) => {
    const households = new Collection({
      type: "base",
      name: "households",
      fields: [
        { type: "text", name: "name", max: 100 },
        // Counter bumped by every accepted write. A phone remembers the
        // last value it saw and asks for the rows above it.
        { type: "number", name: "rev", onlyInt: true, min: 0 },
        { type: "autodate", name: "created", onCreate: true },
      ],
    });
    app.save(households);

    const users = app.findCollectionByNameOrId("users");
    // No public sign-up: an account is only created by an invitation.
    users.listRule = null;
    users.viewRule = null;
    users.createRule = null;
    users.updateRule = null;
    users.deleteRule = null;
    users.passwordAuth.enabled = true;
    users.oauth2.enabled = false;
    users.authToken.duration = 7776000; // 90 days, the phone renews it
    users.fields.add(
      new RelationField({
        name: "household",
        collectionId: households.id,
        maxSelect: 1,
        cascadeDelete: true,
      }),
    );
    app.save(users);

    app.save(
      new Collection({
        type: "base",
        name: "household_rows",
        fields: [
          {
            type: "relation",
            name: "household",
            collectionId: households.id,
            maxSelect: 1,
            required: true,
            cascadeDelete: true,
          },
          { type: "text", name: "kind", required: true, max: 50 },
          { type: "text", name: "row", required: true, max: 200 },
          // Opaque JSON written by the app. The server never reads it, so a
          // newer app can add fields without a server update.
          { type: "text", name: "data", max: 2000000 },
          { type: "bool", name: "deleted" },
          { type: "number", name: "rev", onlyInt: true, min: 0 },
          // Ids of the last writes accepted on this row, comma-separated:
          // how a phone that lost the answer learns its write went through.
          { type: "text", name: "writes", max: 5000 },
          { type: "autodate", name: "updated", onCreate: true, onUpdate: true },
        ],
        indexes: [
          "CREATE UNIQUE INDEX idx_household_rows_key ON household_rows (household, kind, `row`)",
          "CREATE INDEX idx_household_rows_rev ON household_rows (household, rev)",
        ],
      }),
    );

    app.save(
      new Collection({
        type: "base",
        name: "household_photos",
        fields: [
          {
            type: "relation",
            name: "household",
            collectionId: households.id,
            maxSelect: 1,
            required: true,
            cascadeDelete: true,
          },
          { type: "text", name: "hash", required: true, max: 64 },
          { type: "file", name: "file", maxSelect: 1, maxSize: 8388608 },
          { type: "autodate", name: "created", onCreate: true },
        ],
        indexes: [
          "CREATE UNIQUE INDEX idx_household_photos_key ON household_photos (household, hash)",
        ],
      }),
    );

    app.save(
      new Collection({
        type: "base",
        name: "household_invites",
        fields: [
          { type: "text", name: "code", required: true, max: 20 },
          // Empty on the first invitation: using it creates the household.
          {
            type: "relation",
            name: "household",
            collectionId: households.id,
            maxSelect: 1,
            cascadeDelete: true,
          },
          { type: "date", name: "expires", required: true },
          { type: "autodate", name: "created", onCreate: true },
        ],
        indexes: [
          "CREATE UNIQUE INDEX idx_household_invites_code ON household_invites (code)",
        ],
      }),
    );

    // One backup every night, the last 7 kept, in pb_data/backups.
    const settings = app.settings();
    settings.meta.appName = "Foyer";
    settings.backups.cron = "0 3 * * *";
    settings.backups.cronMaxKeep = 7;
    app.save(settings);
  },
  (app) => {
    for (const name of [
      "household_invites",
      "household_photos",
      "household_rows",
    ]) {
      app.delete(app.findCollectionByNameOrId(name));
    }
    const users = app.findCollectionByNameOrId("users");
    users.fields.removeByName("household");
    app.save(users);
    app.delete(app.findCollectionByNameOrId("households"));
  },
);
