/// <reference path="../pb_data/types.d.ts" />

// Household sync API. Handlers run in isolated contexts, so the shared code
// is in household_lib.js and required inside each one.

routerAdd("GET", "/api/household/info", (e) =>
  e.json(200, { app: "ont-household", version: 1 }),
);

// Creates an account from an invitation. The phone picks a random password
// and keeps it, so nobody has one to remember.
routerAdd("POST", "/api/household/join", (e) => {
  const lib = require(`${__hooks}/household_lib.js`);
  return e.json(200, lib.join(e.requestInfo().body));
});

routerAdd(
  "POST",
  "/api/household/sync",
  (e) => {
    const lib = require(`${__hooks}/household_lib.js`);
    return e.json(200, lib.sync(e.auth, e.requestInfo().body));
  },
  $apis.requireAuth("users"),
);

routerAdd(
  "GET",
  "/api/household/members",
  (e) => {
    const lib = require(`${__hooks}/household_lib.js`);
    return e.json(200, lib.members(e.auth));
  },
  $apis.requireAuth("users"),
);

routerAdd(
  "DELETE",
  "/api/household/members/{id}",
  (e) => {
    const lib = require(`${__hooks}/household_lib.js`);
    lib.removeMember(e.auth, e.request.pathValue("id"));
    return e.noContent(204);
  },
  $apis.requireAuth("users"),
);

routerAdd(
  "POST",
  "/api/household/invites",
  (e) => {
    const lib = require(`${__hooks}/household_lib.js`);
    return e.json(200, lib.createInvite(lib.householdOf(e.auth)));
  },
  $apis.requireAuth("users"),
);

routerAdd(
  "PUT",
  "/api/household/photos/{hash}",
  (e) => {
    const lib = require(`${__hooks}/household_lib.js`);
    lib.savePhoto(
      e.auth,
      e.request.pathValue("hash"),
      toBytes(e.request.body, lib.MAX_PHOTO_BYTES + 1),
    );
    return e.noContent(204);
  },
  $apis.requireAuth("users"),
);

routerAdd(
  "GET",
  "/api/household/photos/{hash}",
  (e) => {
    const lib = require(`${__hooks}/household_lib.js`);
    const photo = lib.findPhoto(e.auth, e.request.pathValue("hash"));
    if (!photo) throw new NotFoundError("Unknown photo.");
    const fs = $app.newFilesystem();
    try {
      const name = photo.getString("file");
      fs.serve(e.response, e.request, photo.baseFilesPath() + "/" + name, name);
    } finally {
      fs.close();
    }
  },
  $apis.requireAuth("users"),
);

// `pocketbase first-invite` prints the code that creates the household. The
// install script turns it into a QR code.
$app.rootCmd.addCommand(
  new Command({
    use: "first-invite",
    short: "Prints an invitation code that creates a new household",
    run: () => {
      const lib = require(`${__hooks}/household_lib.js`);
      console.log(lib.createInvite("").code);
    },
  }),
);

cronAdd("household-cleanup", "30 3 * * *", () => {
  const lib = require(`${__hooks}/household_lib.js`);
  lib.cleanup();
});
