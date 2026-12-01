# One-time Google login for the depth wallpaper's agenda and to-do widgets: prints the token JSON to store in sops.
# Uses Google's desktop-app flow: the browser signs in and sends the code back to a server on 127.0.0.1.

import http.server
import json
import secrets
import subprocess
import sys
import urllib.parse
import urllib.request

AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth"
TOKEN_URL = "https://oauth2.googleapis.com/token"
# Read-only: the widgets show the calendar and the task lists but never change them.
SCOPES = "https://www.googleapis.com/auth/calendar.readonly https://www.googleapis.com/auth/tasks.readonly"


# Asks for the OAuth client, signs in through the browser and prints the token JSON.
def main():
    client_id = input("OAuth client ID: ").strip()
    client_secret = input("OAuth client secret: ").strip()
    code, redirect_uri = sign_in(client_id)
    refresh_token = trade_code(client_id, client_secret, code, redirect_uri)
    print(
        "\nPut this line in cartography-private as the token value of secrets/google.yaml (sops):\n"
        + json.dumps(
            {
                "client_id": client_id,
                "client_secret": client_secret,
                "refresh_token": refresh_token,
            }
        )
    )


# Opens Google's consent page and waits for its redirect to a one-shot local server; returns the code.
def sign_in(client_id):
    state = secrets.token_urlsafe(16)
    reply = {}

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            reply.update(urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query))
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b"Signed in. You can close this tab.")

        def log_message(self, *_):
            pass

    server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
    redirect_uri = f"http://127.0.0.1:{server.server_port}"
    query = urllib.parse.urlencode(
        {
            "client_id": client_id,
            "redirect_uri": redirect_uri,
            "response_type": "code",
            "scope": SCOPES,
            "state": state,
            "access_type": "offline",  # ask for a refresh token
            "prompt": "consent",  # and get a new one even if this client was approved before
        }
    )
    url = f"{AUTH_URL}?{query}"
    print(f"\nOpening your browser; if it does not open, visit:\n{url}\n")
    subprocess.run(["xdg-open", url], check=False)
    server.handle_request()
    if reply.get("state") != [state] or "code" not in reply:
        sys.exit(f"Sign-in failed: {reply.get('error', ['no code returned'])[0]}")
    return reply["code"][0], redirect_uri


# Trades the one-time code for the refresh token the widgets keep.
def trade_code(client_id, client_secret, code, redirect_uri):
    form = urllib.parse.urlencode(
        {
            "client_id": client_id,
            "client_secret": client_secret,
            "code": code,
            "redirect_uri": redirect_uri,
            "grant_type": "authorization_code",
        }
    ).encode()
    with urllib.request.urlopen(
        urllib.request.Request(TOKEN_URL, data=form), timeout=10
    ) as reply:
        return json.loads(reply.read())["refresh_token"]


main()
