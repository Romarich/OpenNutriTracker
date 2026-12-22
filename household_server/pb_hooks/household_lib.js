/// <reference path="../pb_data/types.d.ts" />

const MAX_PHOTO_BYTES = 8 * 1024 * 1024;
const PAGE_SIZE = 200;
const MAX_CHANGES = 500;
const KEPT_WRITES = 30;
const INVITE_HOURS = 48;
// No 0/O, 1/I/L: the code is sometimes typed by hand.
const CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";

function text(value, max, name) {
  if (typeof value !== "string" || !value.length || value.length > max) {
    throw new BadRequestError(`Invalid ${name}.`);
  }
  return value;
}

function first(app, collection, filter, params) {
  return app.findRecordsByFilter(collection, filter, "", 1, 0, params)[0];
}

function householdOf(auth) {
  const id = auth.getString("household");
  if (!id) throw new ForbiddenError("No household.");
  return id;
}

function createInvite(householdId) {
  const record = new Record(
    $app.findCollectionByNameOrId("household_invites"),
  );
  record.set("code", $security.randomStringWithAlphabet(10, CODE_ALPHABET));
  record.set("household", householdId);
  const expires = new Date(Date.now() + INVITE_HOURS * 3600 * 1000);
  record.set("expires", expires.toISOString().replace("T", " "));
  $app.save(record);
  return { code: record.getString("code"), expires: expires.toISOString() };
}

function join(body) {
  const code = text(body.code, 40, "code")
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, "");
  const name = text(body.name, 100, "name").trim();
  const password = text(body.password, 70, "password");
  if (password.length < 20) throw new BadRequestError("Invalid password.");

  let user;
  let household;
  $app.runInTransaction((tx) => {
    const invite = first(
      tx,
      "household_invites",
      "code = {:code} && expires > @now",
      { code: code },
    );
    if (!invite) throw new BadRequestError("invite_invalid");

    const householdId = invite.getString("household");
    if (householdId) {
      household = tx.findRecordById("households", householdId);
    } else {
      household = new Record(tx.findCollectionByNameOrId("households"));
      household.set("name", name);
      household.set("rev", 0);
      tx.save(household);
    }

    user = new Record(tx.findCollectionByNameOrId("users"));
    // PocketBase wants an email to sign in with. This one is only a login
    // name: nothing is ever sent to it.
    user.set("email", $security.randomString(20).toLowerCase() + "@foyer.invalid");
    user.set("name", name);
    user.set("password", password);
    user.set("household", household.id);
    tx.save(user);
    tx.delete(invite);
  });
  return {
    token: user.newAuthToken(),
    user: user.id,
    login: user.getString("email"),
    household: household.id,
  };
}

/// Applies the phone's changes, then returns every row above `since`.
///
/// A change is accepted only when `baseRev` is still the row's revision,
/// i.e. when the phone had seen the latest version. Otherwise nothing is
/// written: the phone finds the other version among the returned rows,
/// merges and sends again. No phone's clock is involved.
function sync(auth, body) {
  const householdId = householdOf(auth);
  const since = Math.max(0, Number(body.since) || 0);
  const changes = Array.isArray(body.changes) ? body.changes : [];
  if (changes.length > MAX_CHANGES) throw new BadRequestError("Too many changes.");

  const results = [];
  let page;
  let rev;
  $app.runInTransaction((tx) => {
    const household = tx.findRecordById("households", householdId);
    rev = household.getInt("rev");
    const before = rev;
    const collection = tx.findCollectionByNameOrId("household_rows");

    for (const change of changes) {
      const kind = text(change.kind, 50, "kind");
      const id = text(change.id, 200, "id");
      const write = text(change.write, 60, "write");
      let row = first(
        tx,
        "household_rows",
        "household = {:h} && kind = {:k} && row = {:r}",
        { h: householdId, k: kind, r: id },
      );
      const writes = row
        ? row.getString("writes").split(",").filter((w) => w)
        : [];
      if (writes.indexOf(write) >= 0) {
        // Sent twice because the first answer got lost.
        // The revision is only right when nobody wrote after it.
        const last = writes[writes.length - 1] === write;
        results.push({
          kind: kind,
          id: id,
          accepted: true,
          rev: last ? row.getInt("rev") : 0,
        });
        continue;
      }
      if ((row ? row.getInt("rev") : 0) !== (Number(change.baseRev) || 0)) {
        results.push({ kind: kind, id: id, accepted: false });
        continue;
      }
      if (!row) {
        row = new Record(collection);
        row.set("household", householdId);
        row.set("kind", kind);
        row.set("row", id);
      }
      rev++;
      if (change.deleted === true) {
        row.set("deleted", true);
      } else {
        row.set("deleted", false);
        row.set("data", text(change.data, 2000000, "data"));
      }
      row.set("rev", rev);
      row.set("writes", writes.concat(write).slice(-KEPT_WRITES).join(","));
      tx.save(row);
      results.push({ kind: kind, id: id, accepted: true, rev: rev });
    }
    if (rev !== before) {
      household.set("rev", rev);
      tx.save(household);
    }

    page = tx.findRecordsByFilter(
      "household_rows",
      "household = {:h} && rev > {:since}",
      "rev",
      PAGE_SIZE + 1,
      0,
      { h: householdId, since: since },
    );
  });

  const more = page.length > PAGE_SIZE;
  if (more) page = page.slice(0, PAGE_SIZE);
  return {
    results: results,
    rows: page.map((r) => ({
      kind: r.getString("kind"),
      id: r.getString("row"),
      data: r.getBool("deleted") ? null : r.getString("data"),
      rev: r.getInt("rev"),
    })),
    // Where the next request starts from.
    cursor: more ? page[page.length - 1].getInt("rev") : rev,
    // Lower than a phone's cursor only after an old backup was restored.
    rev: rev,
    more: more,
  };
}

function members(auth) {
  return {
    members: $app
      .findRecordsByFilter("users", "household = {:h}", "created", 50, 0, {
        h: householdOf(auth),
      })
      .map((u) => ({
        id: u.id,
        name: u.getString("name"),
        me: u.id === auth.id,
      })),
  };
}

/// Removes an account, one's own when leaving. The shared data stays.
function removeMember(auth, id) {
  const user = first($app, "users", "id = {:id} && household = {:h}", {
    id: id,
    h: householdOf(auth),
  });
  if (!user) throw new NotFoundError("Unknown member.");
  $app.delete(user);
}

function findPhoto(auth, hash) {
  return first($app, "household_photos", "household = {:h} && hash = {:hash}", {
    h: householdOf(auth),
    hash: hash,
  });
}

function savePhoto(auth, hash, bytes) {
  if (!/^[0-9a-f]{40}$/.test(hash)) throw new BadRequestError("Invalid hash.");
  if (!bytes.length || bytes.length > MAX_PHOTO_BYTES) {
    throw new BadRequestError("Invalid photo.");
  }
  if (findPhoto(auth, hash)) return;
  const record = new Record($app.findCollectionByNameOrId("household_photos"));
  record.set("household", householdOf(auth));
  record.set("hash", hash);
  record.set("file", $filesystem.fileFromBytes(bytes, hash + ".webp"));
  $app.save(record);
}

function cleanup() {
  const expired = $app.findRecordsByFilter(
    "household_invites",
    "expires <= @now",
    "",
    0,
    0,
  );
  for (const invite of expired) $app.delete(invite);
}

module.exports = {
  MAX_PHOTO_BYTES,
  householdOf,
  createInvite,
  join,
  sync,
  members,
  removeMember,
  findPhoto,
  savePhoto,
  cleanup,
};
