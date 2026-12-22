# Copyright © 2017 Tom Hacohen
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, version 3.
#
# This library is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <http://www.gnu.org/licenses/>.

import os
import random
import string

import etebase as Etebase

from ciphwren_dav.config import (
    CREDS_FILE,
    DATA_DIR,
    HTPASSWD_FILE,
)

from . import local_cache
from .radicale.creds import Credentials
from .radicale.etesync_cache import etesync_for_user


class Htpasswd:
    def __init__(self, filename):
        self.filename = filename
        self.load()

    def load(self):
        if os.path.exists(self.filename):
            with open(self.filename, "r") as f:
                self.content = dict(map(lambda x: x.strip(), line.split(":", 1)) for line in f)
        else:
            self.content = {}

    def save(self):
        with open(self.filename, "w") as f:
            for name, password in self.content.items():
                print("{}:{}".format(name, password), file=f)

    def get(self, username):
        return self.content.get(username, None)

    def set(self, username, password):
        self.content[username] = password

    def delete(self, username):
        self.content.pop(username, None)

    def list(self):
        for item in self.content.keys():
            yield item


class Manager:
    def __init__(self, config_dir=DATA_DIR, htpasswd_file=HTPASSWD_FILE, creds_file=CREDS_FILE):
        if not os.path.exists(config_dir):
            os.makedirs(config_dir, mode=0o700)

        self.htpasswd = Htpasswd(htpasswd_file)
        self.creds = Credentials(creds_file)

        if not os.path.exists(htpasswd_file):
            # Create a missing htpasswd file if missing
            self.htpasswd.save()

    def _generate_pasword(self):
        return "".join(
            [random.choice(string.ascii_uppercase + string.ascii_lowercase + string.digits) for i in range(16)]
        )

    def validate_username(self, username):
        if username is None:
            raise RuntimeError("Username is required")
        if ":" in username:
            raise RuntimeError("Username can't include a colon.")
        return self.htpasswd.get(username) is not None

    def check_login(self, username, password) -> None:
        server_url = self.creds.get_server_url(username)
        client = Etebase.Client("ciphwren-dav", server_url)
        etebase = Etebase.Account.login(client, username, password)
        etebase.logout()

    def add(self, username, password, remote_url):
        exists = self.validate_username(username)
        if exists:
            raise RuntimeError("User already exists. Delete first if you'd like to override settings.")

        print("Logging in")
        client = Etebase.Client("ciphwren-dav", remote_url)
        etebase = Etebase.Account.login(client, username, password)

        print("Saving config")
        generated_password = self._generate_pasword()
        self.htpasswd.set(username, generated_password)
        self.creds.set_etebase(username, etebase.save(None), remote_url)
        self.htpasswd.save()
        self.creds.save()

        print("Initializing account")
        try:
            col_mgr = etebase.get_collection_manager()
            fetch_options = Etebase.FetchOptions().limit(1)
            collections = col_mgr.list(local_cache.COL_TYPES, fetch_options)

            # This means its a new account, so create default collections
            if len(list(collections.data)) == 0:
                wanted = [
                    ["etebase.vcard", "My Contacts"],
                    ["etebase.vevent", "My Calendar"],
                    ["etebase.vtodo", "My Tasks"],
                ]
                try:
                    for [col_type, name] in wanted:
                        meta = {"name": name, "mtime": local_cache.get_millis()}
                        col = col_mgr.create(col_type, meta, b"")
                        col_mgr.upload(col)
                except Exception as e:
                    print("Failed creating default collections (skipping). Reason:", e)
                    pass
        except Exception as e:
            # Remove the username on error
            self.htpasswd.delete(username)
            self.creds.delete(username)
            self.htpasswd.save()
            self.creds.save()
            raise e

        return self.get(username)

    def delete(self, username):
        exists = self.validate_username(username)
        if not exists:
            raise RuntimeError("User not found")

        try:
            with etesync_for_user(username) as (etesync, _):
                etesync.clear_user()
        except Exception as e:
            print("Failed removing user cache", e)

        self.htpasswd.delete(username)
        self.creds.delete(username)
        self.htpasswd.save()
        self.creds.save()

    def get(self, username):
        exists = self.validate_username(username)
        if not exists:
            raise RuntimeError("User not found")

        return self.htpasswd.get(username)

    def list(self):
        for user in self.htpasswd.list():
            yield user
