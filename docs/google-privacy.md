# 🔒 Privacy policy: cartography desktop widgets

This Google OAuth client is mine, for one person, and it is used only by the desktop widgets of my NixOS configuration (the depth wallpaper's agenda and to-do list).

- **What it reads:** your Google Calendar events and Google Tasks lists, read-only (`calendar.readonly`, `tasks.readonly`). It never creates, changes or deletes anything.
- **Where the data goes:** nowhere. Events and tasks are fetched straight from Google to the machine and drawn on the desktop. Nothing is stored, logged, shared or sent to any other server.
- **The token:** the refresh token from signing in is kept encrypted with sops in a private repository and decrypted only on my machine, readable only by my user.
- **Revoking access:** remove the app at <https://myaccount.google.com/connections> at any time; the widgets then stop showing your data.

Questions? Open an issue on this repository.
