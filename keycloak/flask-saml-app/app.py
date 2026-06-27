from flask import Flask, render_template, url_for, session, abort, redirect, request
from onelogin.saml2.auth import OneLogin_Saml2_Auth
from onelogin.saml2.utils import OneLogin_Saml2_Utils
from onelogin.saml2 import response as saml_response_module
import json
import os
from urllib.parse import urlparse
import requests
from lxml import etree

# WORKAROUND: Patch OneLogin to skip duplicate attribute validation
# This issue occurs when Keycloak generates duplicate saml:Attribute elements
original_get_attributes = saml_response_module.OneLogin_Saml2_Response._get_attributes

def _get_attributes_patched(self, name):
    """Patched _get_attributes that allows duplicate attributes"""
    attributes = {}
    # Note: We're bypassing the strict duplicate check from OneLogin
    # The original code raises OneLogin_Saml2_ValidationError on duplicates
    nodes = self.assertion_nodes[0].xpath(
        f'./saml:AttributeStatement/saml:Attribute[@Name="{name}"]',
        namespaces={
            'saml': 'urn:oasis:names:tc:SAML:2.0:assertion',
            'samlp': 'urn:oasis:names:tc:SAML:2.0:protocol',
        }
    )
    if not nodes:
        nodes = self.assertion_nodes[0].xpath(
            f'./saml:AttributeStatement/saml:Attribute[@Name="{name}"]',
            namespaces={
                'saml': 'urn:oasis:names:tc:SAML:2.0:assertion',
                'samlp': 'urn:oasis:names:tc:SAML:2.0:protocol',
                'xsi': 'http://www.w3.org/2001/XMLSchema-instance',
            }
        )
    
    attributes = []
    for node in nodes:
        values = node.xpath('./saml:AttributeValue', namespaces={
            'saml': 'urn:oasis:names:tc:SAML:2.0:assertion'
        })
        if values:
            for value in values:
                if value.text:
                    attributes.append(value.text)
                else:
                    # Handle empty attribute values
                    attributes.append('')
    
    return attributes if attributes else None

saml_response_module.OneLogin_Saml2_Response._get_attributes = _get_attributes_patched

app = Flask(__name__)

# Load SAML configuration from environment variables
appConf = {
    "SAML_ENTITY_ID": os.getenv("SAML_ENTITY_ID", "b3e7be83-59b6-4a02-a34d-c2298356f009"),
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


def extract_idp_settings_from_metadata(metadata_xml):
    """Extract IdP settings from SAML metadata"""
    try:
        root = etree.fromstring(metadata_xml.encode())
        ns = {
            'md': 'urn:oasis:names:tc:SAML:2.0:metadata',
            'ds': 'http://www.w3.org/2000/09/xmldsig#'
        }
        
        # Extract entity ID
        entity_id = root.get('entityID', "http://localhost:8080/realms/myorg")
        
        # Extract X509 certificate
        cert_elem = root.find('.//ds:X509Certificate', ns)
        x509cert = cert_elem.text if cert_elem is not None and cert_elem.text else ""
        
        # Extract SSO service URL (prefer HTTP-POST)
        sso_services = root.findall('.//md:SingleSignOnService', ns)
        sso_url = None
        for svc in sso_services:
            binding = svc.get('Binding', '')
            if 'HTTP-POST' in binding:
                sso_url = svc.get('Location')
                break
        
        if not sso_url:
            for svc in sso_services:
                if 'HTTP-Redirect' in svc.get('Binding', ''):
                    sso_url = svc.get('Location')
                    break
        
        if not sso_url:
            sso_url = f"{appConf['SAML_ISSUER_URL']}/protocol/saml"
        
        return {
            'entityId': entity_id,
            'x509cert': x509cert,
            'sso_url': sso_url
        }
    except Exception as e:
        print(f"Error parsing IdP metadata: {e}")
        return {
            'entityId': "http://localhost:8080/realms/myorg",
            'x509cert': "",
            'sso_url': "http://localhost:8080/realms/myorg/protocol/saml"
        }


def init_saml_auth(req):
    """Initialize SAML auth with dynamic IdP metadata"""
    
    # Fetch and parse IdP metadata
    idp_settings = {
        'entityId': "http://localhost:8080/realms/myorg",
        'x509cert': "",
        'sso_url': "http://localhost:8080/realms/myorg/protocol/saml"
    }
    
    metadata_xml = get_idp_metadata()
    if metadata_xml:
        idp_settings = extract_idp_settings_from_metadata(metadata_xml)
    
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
            "entityId": idp_settings['entityId'],
            "singleSignOnService": {
                "url": idp_settings['sso_url'],
                "binding": "urn:oasis:names:tc:SAML:2.0:bindings:HTTP-POST"
            },
            "singleLogoutService": {
                "url": idp_settings['sso_url'],
                "binding": "urn:oasis:names:tc:SAML:2.0:bindings:HTTP-Redirect"
            },
            "x509cert": idp_settings['x509cert']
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
    
    # Check if we should use HTTP-POST binding (returns HTML form)
    login_url = auth.login()
    
    # If auth.login() returns HTML (POST binding), return it directly
    if isinstance(login_url, str) and '<html' in login_url.lower():
        return login_url
    
    # Otherwise it's a redirect URL
    return redirect(login_url)


@app.route("/acs", methods=['POST'])
def acs():
    """Assertion Consumer Service - SAML callback"""
    req = prepare_flask_request(request)
    auth = init_saml_auth(req)
    
    try:
        auth.process_response()
    except Exception as e:
        print(f"SAML error: {type(e).__name__}: {e}")
        import traceback
        traceback.print_exc()
        return f"SAML error: {str(e)}", 400
    
    errors = auth.get_errors()
    if errors:
        error_reason = auth.get_last_error_reason()
        print(f"SAML errors: {error_reason}")
        return f"SAML error: {error_reason}", 400
    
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
