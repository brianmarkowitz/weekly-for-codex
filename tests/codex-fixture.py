#!/usr/bin/python3
"""Offline, synthetic subset of the Codex app-server stdio protocol."""
import json
import os
from pathlib import Path
import sys

personal = "11111111-1111-4111-8111-111111111111"
studio = "22222222-2222-4222-8222-222222222222"
mode = Path("mode").read_text() if Path("mode").exists() else "normal"
active = personal


def emit(**obj):
    print(json.dumps(obj), flush=True)


def respond(result):
    emit(id=req["id"], result=result)


def sign_in(scoped):
    url = "https://auth.openai.com/authorize"
    if scoped and mode != "unscoped":
        url += "?allowed_workspace_id=" + studio
    if mode == "wrong-host":
        url = "https://example.org/authorize"
    if mode == "camel" or not scoped:
        respond({"loginId": "mock", "authUrl": url})
    else:
        respond({"login_id": "mock", "auth_url": url})
    for login in ["unrelated", "mock"]:
        emit(method="account/login/completed", params={"loginId": login, "success": login == "mock"})


for line in sys.stdin:
    req = json.loads(line)
    method = req["method"]
    if method == "initialize":
        assert Path(os.environ["CODEX_HOME"]).resolve() == Path.cwd()
        assert "OPENAI_API_KEY" not in os.environ and "CODEX_TEST_VALUE" not in os.environ
        assert 'cli_auth_credentials_store="file"' in sys.argv
        assert req["params"]["capabilities"]["experimentalApi"]
        respond({})
    elif method == "initialized":
        continue
    elif method == "account/login/start":
        sign_in(False)
    elif method == "accountSession/list":
        if mode == "older":
            emit(id=req["id"], error={"code": -32601, "message": "Unsupported"})
            continue
        respond({"sessions": [
            {"sessionId": "ignored", "isActive": False, "workspaces": []},
            {"sessionId": "live", "isActive": True, "selectedWorkspaceAccountId": active,
             "workspaces": [
                 {"accountId": personal, "kind": "personal"},
                 {"accountId": studio, "name": "Northwind"},
                 {"accountId": studio, "name": "Duplicate"},
                 {"accountId": "33333333-3333-4333-8333-333333333333", "isDeactivated": True},
                 {"accountId": "invalid"}
             ]}
        ]})
    elif method == "accountSession/switch":
        assert req["params"] == {"sessionId": "live", "accountId": studio, "allowBrowserLogin": True}
        if mode != "wrong-id":
            active = studio
        if mode == "silent":
            respond({"sessions": []})
        else:
            sign_in(True)
    elif method == "account/read":
        respond({"userId": "member", "account": {"planType": "plus" if active == personal else "team",
                                                "email": "person@example.com"}})
    elif method == "account/rateLimits/read":
        assert req["params"].get("excludeResetCreditDetails") is False
        weekly = {"windowDurationMins": 10080, "usedPercent": 37 if active == personal else 82,
                  "resetsAt": 1800150000}
        short = {"windowDurationMins": 300, "usedPercent": 12}
        first, second = (short, weekly) if active == personal else (weekly, short)
        bank = None if mode == "older" else {"availableCount": 2, "credits": [
            {"id": "sample", "status": "available", "expiresAt": 1800150000}
        ]}
        respond({"accountId": active, "rateLimitResetCredits": bank, "rateLimits": {"primary": short},
                 "rateLimitsByLimitId": {"codex": {"primary": first, "secondary": second}}})
    else:
        raise ValueError("Unexpected method")
