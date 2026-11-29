"""Score a model reply to a dumped prompt: valid JSON, every resident answered, actions offered.

usage: python check_reply.py <user_prompt.json> <reply.json>
"""
import json
import sys


def main(prompt_path: str, reply_path: str) -> int:
    context = json.load(open(prompt_path, encoding="utf-8"))
    text = open(reply_path, encoding="utf-8").read().strip()
    try:
        reply = json.loads(text)
    except json.JSONDecodeError as error:
        print("INVALID JSON:", error)
        return 1
    missing, bad_action, empty_thought, ok = [], [], [], 0
    for entry in context:
        rid = entry["id"]
        answer = reply.get(rid)
        if not isinstance(answer, dict):
            missing.append(rid)
            continue
        offered = set(entry.get("offered_actions", []))
        offered |= {goal.get("id") for goal in entry.get("goal_ledger", [])}
        action = answer.get("action")
        if action is not None and action not in offered:
            bad_action.append((rid, action))
        if not str(answer.get("thought", "")).strip():
            empty_thought.append(rid)
        if action is None or action in offered:
            ok += 1
    extra = [key for key in reply if key not in {entry["id"] for entry in context}]
    print(f"residents {len(context)}, usable {ok}, missing {missing}, bad actions {bad_action}, "
          f"empty thoughts {empty_thought}, unknown ids {extra}")
    return 0 if not (missing or bad_action or empty_thought) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2]))
