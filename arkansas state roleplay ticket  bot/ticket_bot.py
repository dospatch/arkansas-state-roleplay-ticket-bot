"""
Enhanced Ticket Bot
- Loads token from env / .env
- Adds intents.members for reliable role checks
- Sanitizes channel names
- Prevents duplicate tickets
- Checks category and permissions
- Better claim & close behavior

Usage:
1. Create a `.env` with TICKET_BOT_TOKEN
2. pip install -r requirements.txt
3. python ticket_bot.py

Do NOT commit your token to source control.
"""

import os
import re
import asyncio
import logging
from typing import Optional

import discord
from discord.ext import commands
from dotenv import load_dotenv

# load .env if present
load_dotenv()

TOKEN = os.getenv("TICKET_BOT_TOKEN")
if not TOKEN:
    raise SystemExit("Missing TICKET_BOT_TOKEN environment variable. Add it to your env or .env file.")

# --- CONFIGURATION ---
PREFIX = "!"
# Read staff role ids (comma-separated) and category id from environment.
# Supply either STAFF_ROLE_ID or STAFF_ROLE_IDS (comma-separated) in .env
_raw_staff = os.getenv("STAFF_ROLE_IDS") or os.getenv("STAFF_ROLE_ID") or ""
STAFF_ROLE_IDS = [int(x.strip()) for x in _raw_staff.split(",") if x.strip().isdigit()]
TICKET_CATEGORY_ID = int(os.getenv("TICKET_CATEGORY_ID", "0"))

# Intents
intents = discord.Intents.default()
intents.message_content = True
intents.members = True

bot = commands.Bot(command_prefix=PREFIX, intents=intents)

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("ticket-bot")

# Helpers
_SANITIZE_RE = re.compile(r"[^a-z0-9-]")

def sanitize_name(name: str) -> str:
    s = name.lower().replace(" ", "-")
    s = _SANITIZE_RE.sub("-", s)
    return s[:90]

async def has_manage_channels(guild: discord.Guild) -> bool:
    me = guild.me
    return bool(me and me.guild_permissions.manage_channels)


def get_staff_roles(guild: discord.Guild):
    """Return Role objects for configured staff role IDs."""
    return [r for r in (guild.get_role(rid) for rid in STAFF_ROLE_IDS) if r]


def is_staff_member(member: discord.Member) -> bool:
    """Check whether a member is staff via roles or admin perms."""
    if member.guild_permissions.administrator:
        return True
    for rid in STAFF_ROLE_IDS:
        role = member.guild.get_role(rid)
        if role and role in member.roles:
            return True
    return False

# Views
class TicketControlView(discord.ui.View):
    def __init__(self):
        super().__init__(timeout=None)

    @discord.ui.button(label="🔒 Close", style=discord.ButtonStyle.gray, custom_id="close_t")
    async def close_button(self, interaction: discord.Interaction, button: discord.ui.Button):
        """Only staff or administrators can close tickets."""
        if not is_staff_member(interaction.user):
            await interaction.response.send_message("❌ Staff only.", ephemeral=True)
            return

        await interaction.response.send_message("🔒 Closing in 5s...", ephemeral=False)
        await asyncio.sleep(5)
        try:
            await interaction.channel.delete()
        except Exception as e:
            logger.exception("Failed to delete ticket channel: %s", e)

    @discord.ui.button(label="🙋‍♂️ Claim", style=discord.ButtonStyle.gray, custom_id="claim_t")
    async def claim_button(self, interaction: discord.Interaction, button: discord.ui.Button):
        if not is_staff_member(interaction.user):
            await interaction.response.send_message("❌ Staff only.", ephemeral=True)
            return

        # Set channel topic and announce claim
        try:
            await interaction.channel.edit(topic=f"Claimed by {interaction.user}")
        except Exception:
            pass
        await interaction.response.send_message(f"✅ Claimed by {interaction.user.mention}")

class TicketSelectionView(discord.ui.View):
    def __init__(self):
        super().__init__(timeout=60)

    async def create_t(self, interaction: discord.Interaction, name: str):
        guild = interaction.guild
        user = interaction.user
        safe = sanitize_name(user.name)
        channel_name = f"t-{safe}"

        # Prevent duplicate ticket
        existing = discord.utils.get(guild.text_channels, name=channel_name)
        if existing:
            await interaction.response.send_message("❌ You already have an open ticket.", ephemeral=True)
            return

        # Ensure category exists
        category = guild.get_channel(TICKET_CATEGORY_ID)
        if category is None or not isinstance(category, discord.CategoryChannel):
            if await has_manage_channels(guild):
                category = await guild.create_category_channel(name="Tickets")
                logger.info("Created ticket category %s in %s", category, guild)
            else:
                await interaction.response.send_message("❌ Ticket category not found and bot lacks permission to create one. Please set TICKET_CATEGORY_ID to a valid category.", ephemeral=True)
                return

        # Permissions
        overwrites = {
            guild.default_role: discord.PermissionOverwrite(view_channel=False),
            user: discord.PermissionOverwrite(view_channel=True, send_messages=True),
        }
        staff_roles = get_staff_roles(guild)
        for r in staff_roles:
            overwrites[r] = discord.PermissionOverwrite(view_channel=True, send_messages=True) 

        # Create channel
        try:
            chan = await guild.create_text_channel(name=channel_name, overwrites=overwrites, category=category)
        except Exception as e:
            logger.exception("Failed to create ticket channel: %s", e)
            await interaction.response.send_message("❌ Failed to create ticket channel. Check bot permissions.", ephemeral=True)
            return

        embed = discord.Embed(title=name, description="Support will be with you shortly.", color=discord.Color.green())
        staff_mentions = " ".join(f"<@&{rid}>" for rid in STAFF_ROLE_IDS) if STAFF_ROLE_IDS else ""
        await chan.send(content=f"{user.mention} {('| ' + staff_mentions) if staff_mentions else ''}", embed=embed, view=TicketControlView())
        await interaction.response.send_message(f"✅ Created: {chan.mention}", ephemeral=True)

    @discord.ui.button(label="Partnership", style=discord.ButtonStyle.gray)
    async def p(self, i, b):
        await self.create_t(i, "Partnership")

    @discord.ui.button(label="Staff Support Ticket", style=discord.ButtonStyle.gray)
    async def s(self, i, b):
        await self.create_t(i, "Staff Support")

class MainTicketView(discord.ui.View):
    def __init__(self):
        super().__init__(timeout=None)

    @discord.ui.button(label="Create ticket", emoji="📩", style=discord.ButtonStyle.gray, custom_id="main_t")
    async def c(self, i, b):
        await i.response.send_message("Select category:", view=TicketSelectionView(), ephemeral=True)

# Events & Commands
@bot.event
async def on_ready():
    bot.add_view(MainTicketView())
    bot.add_view(TicketControlView())
    logger.info("Ticket Bot is Online as %s", bot.user)

@bot.command()
@commands.has_permissions(administrator=True)
async def ticket_setup(ctx: commands.Context):
    embed = discord.Embed(title="Support", description="Click the button below to open a ticket.", color=discord.Color.green())
    await ctx.send(embed=embed, view=MainTicketView())

@ticket_setup.error
async def ticket_setup_error(ctx: commands.Context, error: Exception):
    if isinstance(error, commands.MissingPermissions):
        await ctx.send("You need administrator permissions to run this command.", delete_after=10)

@bot.event
async def on_command_error(ctx: commands.Context, error: Exception):
    # Let handlers above handle known errors
    if isinstance(error, commands.MissingPermissions):
        return
    logger.exception("Unhandled command error: %s", error)

if __name__ == '__main__':
    bot.run(TOKEN)
