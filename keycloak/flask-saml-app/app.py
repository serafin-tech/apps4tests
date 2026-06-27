from flask import Flask, render_template, url_for, session, abort, redirect, request
from onelogin.saml2.auth import OneLogin_Saml2_Auth
from onelogin.saml2.utils import OneLogin_Saml2_Utils
import json
import os
from urllib.parse import urlparse
import requests
from lxml import etree

app = Flask(__name__)

# Load SAML configuration from environment variables
appConf = {
    "SAML_ENTITY_ID": os.getenv("SAML_ENTITY_ID", "http://localhost:5001/metadata"),
    "SAML_ACS_URL": os.getenv("SAML_ACS_URL", "http://localhost:5001/acs"),
    "SAML_ISSUER_URL": os.getenv("SAML_ISSUER_URL", "http://localhost:8080/realms/myorg"),
    "FLASK_SECRET": os.getenv("FLASK_SECRET", "RandomSecret123ForSAMLApp"),
    "FLASK_PORT": int(os.getenv("FLASK_PORT", "5001"))
}

app.secret_key = appConf["FLASK_SECRET"]


def get_idp_metadata():
    """Fetch IdP metadata from Keycloak"""
    try:
        idp_metadata_url = f"{appConf['SAML_ISSUER_URL']}/protocol/saml/descriptor"
        resp = requests.get(idp_metadata_url, timeout=5)
        if resp.status_code == 200:
            return resp.text
    except Exception as e:
        print(f"Error fetching IdP metadata: {e}")
    return None


def extract_cert_from_metadata(metadata_xml):
    """Extract X509 certificate from IdP metadata"""
    try:
        root = etree.fromstring(metadata_xml.encode())
        # Find the X509Certificate element
        ns = {'ds': 'http://www.w3.org/2000/09/xmldsig#', 'md': 'urn:oasis:names:tc:SAML:2.0:metadata'}
        cert_elem = root.find('.//ds:X509Certificate', ns)
        if cert_elem is not None and cert_elem.text:
            return cert_elem.text
    except Exception as e:
        print(f"Error extracting certificate: {e}")
    return None


def init_saml_auth(req):
    """Initialize SAML auth with dynamic IdP metadata"""
    
    # Fetch IdP certificate
    idp_cert = None
    metadata_xml = get_idp_metadata()
    if metadata_xml:
        idp_cert = extract_cert_from_metadata(metadata_xml)
    
    saml_settings = {
        "strict": False,
        "debug": True,
        "sp": {
            "entityId": appConf["SAML_ENTITY_ID"],
            "assertionConsumerService": {
                "url": appConf["SAML_ACS_URL"],
                "binding": "urn:oasis:names:tc:SAML:2.0:bindings:HTTP-POST"
            },
            "singleLogoutService": {
                "url": url_for("logout", _external=True),
                "binding": "urn:oasis:names:tc:SAML:2.0:bindings:HTTP-Redirect"
            },
            "x509cert": "",
            "privateKey": ""
        },
        "idp": {
            "entityId": "http://localhost:8080/realms/myorg",
            "singleSignOnService": {
                "url": "http://localhost:8080/realms/myorg/protocol/saml/login",
                "binding": "urn:oasis:names:tc:SAML:2.0:bindings:HTTP-Redirect"
            },
            "singleLogoutService": {
                "url": "http://localhost:8080/realms/myorg/protocol/saml/logout",
                "binding": "urn:oasis:names:tc:SAML:2.0:bindings:HTTP-Redirect"
            },
            "x509cert": idp_cert if idp_cert else ""
        }
    }
    
    return OneLogin_Saml2_Auth(req, saml_settings)


def prepare_flask_request(request):
    """Prepare Flask request for SAML"""
    url_data = urlparse(request.url)
    return {
        'http_host': request.host,
        'script_name': request.path,
        'get_data': request.args.copy(),
        'post_data': request.form.copy(),
        'http_request_method': request.method,
        'https': 'on' if request.scheme == 'https' else 'off',
    }


@app.route("/")
def home():
    """Home page - show login or user info"""
    return render_template(
        "index.html",
        session=session.get("user"),
        pretty=json.dumps(session.get("user"), indent=4) if session.get("user") else None
    )


@app.route("/login", methods=['GET', 'POST'])
def login():
    """Initiate SAML login"""
    if "user" in session:
        abort(404)
    
    req = prepare_flask_request(request)
    auth = init_saml_auth(req)
    return redirect(auth.login())


@app.route("/acs", methods=['POST'])
def acs():
    """Assertion Consumer Service - SAML callback"""
    req = prepare_flask_request(request)
    auth = init_saml_auth(req)
    auth.process_response()
    
    errors = auth.get_errors()
    if errors:
        error_reason = auth.get_last_error_reason()
        return f"Error: {error_reason}", 400
    
    if not auth.is_authenticated():
        return "Not authenticated", 401
    
    # Extract user attributes from SAML response
    user_data = {
        "nameid": auth.get_nameid(),
        "email": auth.get_attribute("email")[0] if auth.get_attribute("email") else "N/A",
        "given_name": auth.get_attribute("givenName")[0] if auth.get_attribute("givenName") else "N/A",
        "family_name": auth.get_attribute("familyName")[0] if auth.get_attribute("familyName") else "N/A",
        "username": auth.get_attribute("username")[0] if auth.get_attribute("username") else auth.get_nameid(),
        "session_index": auth.get_session_index(),
        "name_id_format": auth.get_nameid_format(),
        "saml_attributes": dict(auth.get_attributes())
    }
    
    session["user"] = user_data
    
    return redirect(url_for("home"))


@app.route("/logout")
def logout():
    """Logout - clear session"""
    session.clear()
    return redirect(url_for("home"))


@app.route("/metadata")
def metadata():
    """Serve SP metadata"""
    req = prepare_flask_request(request)
    auth = init_saml_auth(req)
    saml_metadata = auth.get_settings().get_sp_metadata()
    
    response = app.response_class(
        response=saml_metadata,
        status=200,
        mimetype='application/xml'
    )
    return response


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=appConf["FLASK_PORT"], debug=True)
