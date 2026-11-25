import { readFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";

const api = "https://api.github.com";
const version = "2022-11-28";

export function latestCommentIsFromOwner(comments, ownerLogin) {
  const latest = comments.filter((comment) => comment.user?.type !== "Bot" && !/^\s*<!--\s*(?:gnome-agent|gnome-ticket-usage|VIKUNJA-COMMENT)/i.test(comment.body ?? "")).reduce((current, comment) => {
    if (!current) return comment;
    const timeDifference = Date.parse(comment.created_at) - Date.parse(current.created_at);
    return timeDifference > 0 || (timeDifference === 0 && comment.id > current.id) ? comment : current;
  }, null);
  return latest?.user?.login?.toLowerCase() === ownerLogin.toLowerCase();
}

export function canReleaseBlockedIssue(issue, blockers, statusByNumber) {
  if (issue.status !== "Blocked" || issue.labels.includes("owner-question") || blockers.length === 0) return false;
  return blockers.every((blocker) => {
    if (blocker.state !== "closed") return false;
    const projectStatus = statusByNumber.get(blocker.number);
    return projectStatus === "Done";
  });
}

function createClient({ repo, restToken, projectToken, projectId }) {
  async function request(path, token, options = {}) {
    const response = await fetch(`${api}${path}`, {
      ...options,
      headers: {
        Accept: "application/vnd.github+json",
        Authorization: `Bearer ${token}`,
        "X-GitHub-Api-Version": version,
        ...(options.body ? { "Content-Type": "application/json" } : {}),
      },
    });
    if (response.status === 204) return null;
    const data = await response.json();
    if (!response.ok) throw new Error(`GitHub ${options.method ?? "GET"} ${path} failed (${response.status}): ${data.message ?? "unknown error"}`);
    return data;
  }

  async function graphql(query, variables = {}) {
    const result = await request("/graphql", projectToken, {
      method: "POST",
      body: JSON.stringify({ query, variables }),
    });
    if (result.errors?.length) throw new Error(`Project GraphQL failed: ${result.errors.map((error) => error.message).join("; ")}`);
    return result.data;
  }

  async function paged(path) {
    const records = [];
    for (let page = 1; ; page += 1) {
      const batch = await request(`${path}${path.includes("?") ? "&" : "?"}per_page=100&page=${page}`, restToken);
      records.push(...batch);
      if (batch.length < 100) return records;
    }
  }

  async function projectSnapshot() {
    const query = `query($id: ID!, $cursor: String) {
      node(id: $id) {
        ... on ProjectV2 {
          fields(first: 100) { nodes { ... on ProjectV2FieldCommon { id name } ... on ProjectV2SingleSelectField { options { id name } } } }
          items(first: 100, after: $cursor) {
            nodes {
              id isArchived
              fieldValues(first: 100) { nodes { ... on ProjectV2ItemFieldSingleSelectValue { name field { ... on ProjectV2FieldCommon { name } } } } }
              content { ... on Issue { number state stateReason repository { nameWithOwner } labels(first:100) { nodes { name } } } }
            }
            pageInfo { hasNextPage endCursor }
          }
        }
      }
    }`;
    const items = [];
    let fields;
    let cursor = null;
    do {
      const data = await graphql(query, { id: projectId, cursor });
      if (!data.node) throw new Error("Configured Project could not be read.");
      fields = data.node.fields.nodes;
      const connection = data.node.items;
      items.push(...connection.nodes.filter((item) => !item.isArchived && item.content?.repository?.nameWithOwner === repo));
      cursor = connection.pageInfo.hasNextPage ? connection.pageInfo.endCursor : null;
      if (!connection.pageInfo.hasNextPage) break;
    } while (cursor);
    const statusField = fields.find((field) => field.name === "GNOME Status");
    if (!statusField) throw new Error("GNOME Status field is missing.");
    const statusByNumber = new Map(items.map((item) => [item.content.number, item.fieldValues.nodes.find((value) => value.field?.name === "GNOME Status")?.name]));
    return { fields, items, statusField, statusByNumber };
  }

  async function setProjectStatus(snapshot, item, status) {
    const option = snapshot.statusField.options.find((candidate) => candidate.name === status);
    if (!option) throw new Error(`GNOME Status option '${status}' is missing.`);
    await graphql(`mutation($project: ID!, $item: ID!, $field: ID!, $option: String!) {
      updateProjectV2ItemFieldValue(input: { projectId: $project, itemId: $item, fieldId: $field, value: { singleSelectOptionId: $option } }) { projectV2Item { id } }
    }`, { project: projectId, item: item.id, field: snapshot.statusField.id, option: option.id });
    snapshot.statusByNumber.set(item.content.number, status);
    const issue = await request(`/repos/${repo}/issues/${item.content.number}`, restToken);
    const targetState = status === "Done" ? "closed" : "open";
    if (issue.state !== targetState) {
      await request(`/repos/${repo}/issues/${item.content.number}`, restToken, {
        method: "PATCH",
        body: JSON.stringify(targetState === "closed" ? { state: targetState, state_reason: "completed" } : { state: targetState }),
      });
    }
  }

  return {
    issue: (number) => request(`/repos/${repo}/issues/${number}`, restToken),
    comments: (number) => paged(`/repos/${repo}/issues/${number}/comments`),
    blockers: async (number) => (await paged(`/repos/${repo}/issues/${number}/dependencies/blocked_by`)).map((issue) => issue.repository_url === `${api}/repos/${repo}` ? issue : { state: "unknown" }),
    blocking: async (number) => (await paged(`/repos/${repo}/issues/${number}/dependencies/blocking`)).filter((issue) => issue.repository_url === `${api}/repos/${repo}`),
    projectSnapshot,
    setProjectStatus,
    closeIssue: (number) => request(`/repos/${repo}/issues/${number}`, restToken, { method: "PATCH", body: JSON.stringify({ state: "closed", state_reason: "completed" }) }),
    reopenIssue: (number) => request(`/repos/${repo}/issues/${number}`, restToken, { method: "PATCH", body: JSON.stringify({ state: "open" }) }),
  };
}

async function completeOwnerQuestion(issue, snapshot, client) {
  const item = snapshot.items.find((candidate) => candidate.content.number === issue.number);
  if (!item) throw new Error(`Owner question #${issue.number} is not attached to the Project.`);
  await client.setProjectStatus(snapshot, item, "Done");
  console.log(`Closed owner question #${issue.number} after its latest comment from the owner.`);
}

async function releaseDependents(blockerNumber, client, snapshot) {
  const dependents = await client.blocking(blockerNumber);
  for (const dependent of dependents) {
    const issue = await client.issue(dependent.number);
    if (issue.state !== "open") continue;
    const item = snapshot.items.find((candidate) => candidate.content.number === issue.number);
    if (!item) continue;
    const status = snapshot.statusByNumber.get(issue.number);
    const labels = issue.labels.map((label) => label.name);
    const blockers = await client.blockers(issue.number);
    if (canReleaseBlockedIssue({ status, labels }, blockers, snapshot.statusByNumber)) {
      const questions = blockers.filter((blocker) => blocker.labels?.some((label) => label.name === "owner-question"));
      if (questions.length) {
        console.log(`Apply owner decision before dispatching #${issue.number}: ${questions.map((q) => q.html_url ?? "#" + q.number).join(", ")}`);
        continue;
      }
      await client.setProjectStatus(snapshot, item, "Ready");
      console.log(`Moved #${issue.number} to Ready; every recorded blocker is complete.`);
    }
  }
}

async function inspectOwnerQuestion(issueNumber, ownerLogin, client, snapshot) {
  const issue = await client.issue(issueNumber);
  if (issue.pull_request || !issue.labels.some((label) => label.name === "owner-question")) return false;
  const comments = await client.comments(issueNumber);
  const answered = latestCommentIsFromOwner(comments, ownerLogin);
  const item = snapshot.items.find((candidate) => candidate.content.number === issueNumber);
  if (!item) throw new Error(`Owner question #${issueNumber} is not attached to the Project.`);
  const status = snapshot.statusByNumber.get(issueNumber);
  if (answered && issue.state === "open") {
    console.log(`Answered Owner Inbox issue #${issueNumber}.`);
    await completeOwnerQuestion(issue, snapshot, client);
    await releaseDependents(issueNumber, client, snapshot);
    return true;
  }
  if (!answered && issue.state === "closed") {
    await client.setProjectStatus(snapshot, item, "Blocked");
    console.log(`Reopened owner question #${issueNumber}; no owner answer was found.`);
    return true;
  }
  if (answered && issue.state === "closed") {
    if (status !== "Done") await client.setProjectStatus(snapshot, item, "Done");
    await releaseDependents(issueNumber, client, snapshot);
    return true;
  }
  return false;
}

async function reconcileBlockedIssues(client, ownerLogin) {
  const snapshot = await client.projectSnapshot();
  for (const item of snapshot.items) {
    const issue = item.content;
    const status = snapshot.statusByNumber.get(issue.number);
    const question = issue.labels.nodes.some((label) => label.name === "owner-question");
    if (question && (issue.state === "OPEN" || status !== "Done")) {
      await inspectOwnerQuestion(issue.number, ownerLogin, client, snapshot);
    } else if (!question && issue.state === "CLOSED" && issue.stateReason === "COMPLETED" && status !== "Done") {
      await client.setProjectStatus(snapshot, item, "Done");
      console.log(`Recorded closed issue #${issue.number} as Done.`);
    }
  }
  for (const item of snapshot.items) {
    const issue = item.content;
    const status = snapshot.statusByNumber.get(issue.number);
    if (issue.state !== "OPEN" || status !== "Blocked") continue;
    const labels = issue.labels.nodes.map((label) => label.name);
    if (labels.includes("owner-question")) continue;
    const blockers = await client.blockers(issue.number);
    if (canReleaseBlockedIssue({ status, labels }, blockers, snapshot.statusByNumber)) {
      const questions = blockers.filter((blocker) => blocker.labels?.some((label) => label.name === "owner-question"));
      if (questions.length) {
        console.log(`Apply owner decision before dispatching #${issue.number}: ${questions.map((q) => q.html_url ?? "#" + q.number).join(", ")}`);
        continue;
      }
      await client.setProjectStatus(snapshot, item, "Ready");
      console.log(`Moved #${issue.number} to Ready; every recorded blocker is complete.`);
    }
  }
}

export async function runAutomation({ eventName, event, ownerLogin, client }) {
  if (eventName === "issue_comment" && !event.issue.pull_request && event.comment.user.login.toLowerCase() === ownerLogin.toLowerCase()) {
    const snapshot = await client.projectSnapshot();
    const issue = await client.issue(event.issue.number);
    if (issue.labels.some((label) => label.name === "owner-question")) {
      await inspectOwnerQuestion(issue.number, ownerLogin, client, snapshot);
    }
    return;
  }

  if (eventName === "issues" && event.action === "closed" && !event.issue.pull_request) {
    const snapshot = await client.projectSnapshot();
    if (event.issue.labels.some((label) => label.name === "owner-question")) {
      await inspectOwnerQuestion(event.issue.number, ownerLogin, client, snapshot);
    } else {
      const issue = await client.issue(event.issue.number);
      if (issue.state === "closed" && issue.state_reason !== "not_planned") {
        const item = snapshot.items.find((candidate) => candidate.content.number === issue.number);
        if (!item) return;
        if (snapshot.statusByNumber.get(issue.number) !== "Done") await client.setProjectStatus(snapshot, item, "Done");
        await releaseDependents(issue.number, client, snapshot);
      }
    }
    return;
  }

  if (eventName === "schedule") await reconcileBlockedIssues(client, ownerLogin);
}

async function main() {
  if (process.argv[2] === "--reconcile") {
    const root = new URL("../", import.meta.url);
    const config = JSON.parse(await readFile(new URL(".development/gnome-130/github-project.json", root), "utf8"));
    if (config.verified !== true || config.repository !== "ionpunk/gnomeworld" || !config.projectId) {
      throw new Error("The local Gnome World Project configuration is missing or unverified.");
    }
    const token = process.env.GH_TOKEN || process.env.GITHUB_TOKEN || (await readFile(new URL("ght.txt", root), "utf8")).trim();
    const client = createClient({ repo: config.repository, projectId: config.projectId, restToken: token, projectToken: token });
    await reconcileBlockedIssues(client, "ionpunk");
    console.log("Owner Inbox reconciled.");
    return;
  }
  const repo = process.env.GITHUB_REPOSITORY;
  const restToken = process.env.GITHUB_TOKEN;
  const projectToken = process.env.OWNER_INBOX_PROJECT_TOKEN;
  const projectId = process.env.OWNER_INBOX_PROJECT_ID;
  const ownerLogin = process.env.OWNER_GITHUB_LOGIN;
  if (!repo || !restToken || !projectToken || !projectId || !ownerLogin) throw new Error("Missing owner inbox automation configuration.");
  const event = JSON.parse(await readFile(process.env.GITHUB_EVENT_PATH, "utf8"));
  await runAutomation({ eventName: process.env.GITHUB_EVENT_NAME, event, ownerLogin, client: createClient({ repo, restToken, projectToken, projectId }) });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
