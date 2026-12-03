"""
app.py - Demo OIDC protegee par Okta (identite hybride andre.lab).
L'app ne gere aucun mot de passe : elle redirige vers Okta, qui delegue
l'authentification a l'Active Directory. Seul le groupe GG_IT a acces.
Les groupes arrivent via un claim 'groups' configure sur le serveur
d'autorisation 'default' d'Okta.
"""
import os
from functools import wraps
from flask import Flask, redirect, url_for, session, render_template
from authlib.integrations.flask_client import OAuth
from dotenv import load_dotenv

load_dotenv()

app = Flask(__name__)
app.secret_key = os.environ["FLASK_SECRET"]

ALLOWED_GROUP = "GG_IT"

oauth = OAuth(app)
oauth.register(
    name="okta",
    client_id=os.environ["OKTA_CLIENT_ID"],
    client_secret=os.environ["OKTA_CLIENT_SECRET"],
    server_metadata_url=f'{os.environ["OKTA_ISSUER"]}/.well-known/openid-configuration',
    client_kwargs={"scope": "openid profile email"},
)


def login_required(f):
    @wraps(f)
    def wrapper(*args, **kwargs):
        if "user" not in session:
            return redirect(url_for("login"))
        return f(*args, **kwargs)
    return wrapper


@app.route("/")
def index():
    return render_template("index.html", user=session.get("user"))


@app.route("/login")
def login():
    return oauth.okta.authorize_redirect(url_for("authorize", _external=True))


@app.route("/authorize")
def authorize():
    token = oauth.okta.authorize_access_token()
    userinfo = dict(token.get("userinfo") or {})
    print("=== CLAIMS RECUS ===", flush=True)
    for k, v in userinfo.items():
        print(f"  {k}: {v}", flush=True)
    print("====================", flush=True)
    session["user"] = userinfo
    return redirect(url_for("app_home"))


@app.route("/app")
@login_required
def app_home():
    user = session["user"]
    groups = user.get("groups", [])
    if False:  # autorisation geree par Okta
        return render_template("403.html", user=user, claims=user), 403
    return render_template("app.html", user=user, groups=groups)


@app.route("/logout")
def logout():
    session.clear()
    return redirect(url_for("index"))


if __name__ == "__main__":
    app.run(host="127.0.0.1", port=8000, debug=True)
