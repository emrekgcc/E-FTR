"""Cihaza bildirim kaydı ve mesaj teslim kuyruğu."""

from alembic import op
import sqlalchemy as sa

revision = "0004"
down_revision = "0003"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "push_devices",
        sa.Column("token_hash", sa.String(64), nullable=False),
        sa.Column("installation_id", sa.String(1024), nullable=False),
        sa.ForeignKeyConstraint(["token_hash"], ["sessions.token_hash"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("token_hash"),
        sa.UniqueConstraint("installation_id"),
    )
    op.create_table(
        "push_deliveries",
        sa.Column("id", sa.String(36), nullable=False),
        sa.Column("message_id", sa.String(36), nullable=False),
        sa.Column("token_hash", sa.String(64), nullable=False),
        sa.Column("attempts", sa.Integer(), nullable=False),
        sa.Column("available_at", sa.String(40), nullable=False),
        sa.Column("lease_until", sa.String(40), nullable=True),
        sa.ForeignKeyConstraint(["message_id"], ["messages.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["token_hash"], ["push_devices.token_hash"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("message_id", "token_hash"),
    )
    op.create_index("ix_push_deliveries_token_hash", "push_deliveries", ["token_hash"])
    op.create_index("ix_push_deliveries_available_at", "push_deliveries", ["available_at"])


def downgrade():
    raise NotImplementedError("Bu geçişten dönüş için önceki yedeği geri yükleyin.")
