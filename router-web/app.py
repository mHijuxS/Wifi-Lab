#!/usr/bin/env python3
"""
Fake router admin panel.
Serves a login page on 10.0.0.1:80.
Default creds: admin / admin (also a finding!).
Flag is on the dashboard after login.
"""

from flask import Flask, render_template, request, redirect, session, url_for
import os

app = Flask(__name__)
app.secret_key = os.urandom(32)

# Router admin credentials (intentionally weak)
ADMIN_USER = "admin"
ADMIN_PASS = "admin"

FLAG = os.environ.get("FLAG", "FLAG{w1f1_cr4ck3d_wpa2_n00b_t0_pr0}")


@app.route("/")
def index():
    if session.get("authenticated"):
        return redirect(url_for("dashboard"))
    return redirect(url_for("login"))


@app.route("/login", methods=["GET", "POST"])
def login():
    error = None
    if request.method == "POST":
        username = request.form.get("username", "")
        password = request.form.get("password", "")
        if username == ADMIN_USER and password == ADMIN_PASS:
            session["authenticated"] = True
            return redirect(url_for("dashboard"))
        else:
            error = "Invalid credentials"
    return render_template("login.html", error=error)


@app.route("/dashboard")
def dashboard():
    if not session.get("authenticated"):
        return redirect(url_for("login"))
    return render_template("dashboard.html", flag=FLAG)


@app.route("/logout")
def logout():
    session.clear()
    return redirect(url_for("login"))


if __name__ == "__main__":
    # Listen on the AP gateway IP
    bind_host = os.environ.get("BIND_HOST", "10.0.0.1")
    app.run(host=bind_host, port=80, debug=False)
