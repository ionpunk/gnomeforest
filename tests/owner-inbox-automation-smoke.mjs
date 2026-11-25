import assert from "node:assert/strict";
import { canReleaseBlockedIssue, latestCommentIsFromOwner, runAutomation } from "../scripts/owner-inbox-automation.mjs";

const comments = [
  { id: 1, created_at: "2026-11-24T12:00:00Z", user: { login: "agent" } },
  { id: 2, created_at: "2026-11-24T13:00:00Z", user: { login: "ionpunk" } },
];
assert.equal(latestCommentIsFromOwner(comments, "ionpunk"), true);
assert.equal(latestCommentIsFromOwner([...comments, { id: 3, created_at: "2026-11-24T14:00:00Z", user: { login: "agent" } }], "ionpunk"), false);

const statusByNumber = new Map([[10, "Done"], [11, "In Progress"]]);
const blockedTicket = { status: "Blocked", labels: ["Gameplay"] };
assert.equal(canReleaseBlockedIssue(blockedTicket, [{ number: 10, state: "closed" }], statusByNumber), true);
assert.equal(canReleaseBlockedIssue(blockedTicket, [{ number: 10, state: "closed" }, { number: 11, state: "open" }], statusByNumber), false);
assert.equal(canReleaseBlockedIssue(blockedTicket, [{ number: 10, state: "open" }], statusByNumber), false);
assert.equal(canReleaseBlockedIssue(blockedTicket, [], statusByNumber), false);
assert.equal(canReleaseBlockedIssue({ ...blockedTicket, labels: ["owner-question"] }, [{ number: 10, state: "closed" }], statusByNumber), false);

const statuses = new Map([[2, "Blocked"], [3, "Blocked"]]);
const changes = [];
const mockClient = {
  async projectSnapshot() {
    return {
      statusByNumber: new Map(statuses),
      items: [{ content: { number: 2 }, id: "question" }, { content: { number: 3 }, id: "implementation" }],
      statusField: { options: [{ name: "Done", id: "done" }, { name: "Ready", id: "ready" }] },
    };
  },
  async issue(number) {
    return number === 2
      ? { number, state: statuses.get(2) === "Done" ? "closed" : "open", labels: [{ name: "owner-question" }] }
      : { number, state: "open", labels: [] };
  },
  async comments() { return [{ id: 4, created_at: "2026-11-25T12:00:00Z", user: { login: "ionpunk" } }]; },
  async setProjectStatus(_snapshot, item, value) {
    const number = item.content.number;
    statuses.set(number, value);
    _snapshot.statusByNumber.set(number, value);
    changes.push([number, value]);
  },
  async blocking(number) { return number === 2 ? [{ number: 3 }] : []; },
  async blockers(number) { return number === 3 ? [{ number: 2, state: "closed" }] : []; },
};

await runAutomation({
  eventName: "issue_comment",
  event: { action: "created", issue: { number: 2 }, comment: { user: { login: "ionpunk" } } },
  ownerLogin: "ionpunk",
  client: mockClient,
});
assert.deepEqual(changes, [[2, "Done"], [3, "Ready"]]);

console.log("Owner Inbox automation smoke passed.");

assert.equal(canReleaseBlockedIssue(blockedTicket, [{ number: 19, state: "closed" }], statusByNumber), false);
statuses.set(2, "Ready");
statuses.set(3, "Blocked");
changes.length = 0;
mockClient.projectSnapshot = async () => ({
  statusByNumber: new Map(statuses),
  items: [2, 3].map((number) => ({ content: {
    number, state: statuses.get(number) === "Done" ? "CLOSED" : "OPEN",
    labels: { nodes: number === 2 ? [{ name: "owner-question" }] : [] },
  } })),
});
await runAutomation({ eventName: "schedule", ownerLogin: "ionpunk", client: mockClient });
await runAutomation({ eventName: "schedule", ownerLogin: "ionpunk", client: mockClient });
assert.deepEqual(changes, [[2, "Done"], [3, "Ready"]]);

statuses.set(2, "Done");
statuses.set(3, "Blocked");
changes.length = 0;
mockClient.blockers = async () => [{ number: 2, state: "closed", labels: [{ name: "owner-question" }] }];
await runAutomation({ eventName: "schedule", ownerLogin: "ionpunk", client: mockClient });
assert.deepEqual(changes, []);
assert.equal(latestCommentIsFromOwner([{ user: { login: "ionpunk" }, body: "<!-- gnome-agent --> evidence" }], "ionpunk"), false);
