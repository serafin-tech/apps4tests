from flask import Flask, render_template, url_for, session, abort, redirect
from authlib.integrations.flask_client import OAuth
import json
import os
from urllib.parse import quote_plus, urlencode

app = Flask(__name__)

# Backward compatibility: if legacy OAUTH2_ISSUER is set, use it for both paths.
legacy_issuer = os.getenv("OAUTH2_ISSUER")

# Load OAuth configuration from environment variables with sensible defaults
appConf = {
    "OAUTH2_CLIENT_ID": os.getenv("OAUTH2_CLIENT_ID", "test_web_app"),
    "OAUTH2_CLIENT_SECRET": os.getenv("OAUTH2_CLIENT_SECRET", "FXv2ugPyXsF2hN46EoAL3bmvx5MiUdHf"),
    "OAUTH2_ISSUER_INTERNAL": os.getenv("OAUTH2_ISSUER_INTERNAL", legacy_issuer or "http://nginx:8080/realms/myorg"),
    "OAUTH2_ISSUER_PUBLIC": os.getenv("OAUTH2_ISSUER_PUBLIC", legacy_issuer or "http://localhost:8080/realms/myorg"),
    "FLASK_SECRET": os.getenv("FLASK_SECRET", "ALongRandomlyGeneratedString"),
    "FLASK_PORT": int(os.getenv("FLASK_PORT", "5000"))
}

app.secret_key = appConf["FLASK_SECRET"]

oauth = OAuth(app)
oauth.register(
    "myApp",
    client_id=appConf["OAUTH2_CLIENT_ID"],
    client_secret=appConf["OAUTH2_CLIENT_SECRET"],
    client_kwargs={
        "scope": "openid profile email",
        "code_challenge_method": "S256",  # PKCE
    },
    server_metadata_url=f'{appConf["OAUTH2_ISSUER_INTERNAL"]}/.well-known/openid-configuration',
    authorize_url=f'{appConf["OAUTH2_ISSUER_PUBLIC"]}/protocol/openid-connect/auth',
)


@app.route("/")
def home():
    user_data = session.get("user")
    return render_template(
        "index.html",
        session=user_data,
        pretty=json.dumps(user_data, indent=4),
        has_id_token="id_token" in (user_data or {}),
    )


@app.route("/login")
def login():
    if "user" in session:
        abort(404)
    return oauth.myApp.authorize_redirect(redirect_uri=url_for("callback", _external=True))


@app.route("/logout")
def logout():
    user_data = session.get("user", {})
    id_token = user_data.get("id_token")
    
    if not id_token:
        # If no id_token, still clear session and redirect to Keycloak logout
        session.clear()
        return redirect(
            appConf["OAUTH2_ISSUER_PUBLIC"]
            + "/protocol/openid-connect/logout?"
            + urlencode(
                {
                    "post_logout_redirect_uri": url_for("loggedout", _external=True),
                },
                quote_via=quote_plus,
            )
        )
    
    session.clear()
    return redirect(
        appConf["OAUTH2_ISSUER_PUBLIC"]
        + "/protocol/openid-connect/logout?"
        + urlencode(
            {
                "post_logout_redirect_uri": url_for("loggedout", _external=True),
                "id_token_hint": id_token,
            },
            quote_via=quote_plus,
        )
    )


@app.route("/loggedout")
def loggedout():
    if "user" in session:
        abort(404)
    return redirect(url_for("home"))


@app.route("/callback")
def callback():
    token = oauth.myApp.authorize_access_token(
        claims_options={
            "iss": {
                "values": [
                    appConf["OAUTH2_ISSUER_PUBLIC"],
                    appConf["OAUTH2_ISSUER_INTERNAL"],
                ]
            }
        }
    )
    app.logger.info(f"Token keys: {token.keys()}")
    app.logger.info(f"Has id_token: {'id_token' in token}")
    session["user"] = token
    return redirect(url_for("home"))


@app.route("/debug/token")
def debug_token():
    user_data = session.get("user", {})
    return {
        "keys": list(user_data.keys()),
        "has_id_token": "id_token" in user_data,
        "token_sample": {k: v[:50] if isinstance(v, str) else v for k, v in list(user_data.items())[:3]}
    }


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=appConf["FLASK_PORT"], debug=True)
