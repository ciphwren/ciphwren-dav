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

import logging

from radicale.auth import htpasswd

from .etesync_cache import UnsupportedAccount, etesync_for_user

logger = logging.getLogger("ciphwren-dav")


class Auth(htpasswd.Auth):
    """htpasswd login that refuses accounts ciphwren-dav can't open, before the storage touches them."""

    def __init__(self, configuration):
        super().__init__(configuration)
        # Radicale keys its failed-login delay, login cache and limiter on the type; ours is a module path
        self._type = "htpasswd"

    def _login(self, login, password):
        user = super()._login(login, password)
        if not user:
            return user
        try:
            with etesync_for_user(user):
                pass
        except UnsupportedAccount as e:
            logger.warning("%s", e)
            return ""
        return user
