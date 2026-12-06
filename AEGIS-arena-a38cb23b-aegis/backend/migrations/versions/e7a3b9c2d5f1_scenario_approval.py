"""Add durable scenario-level approval decisions.

Revision ID: e7a3b9c2d5f1
Revises: b3a1d0c4e21f
"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision = "e7a3b9c2d5f1"
down_revision = "b3a1d0c4e21f"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "scenario_approvals",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("scenario_id", postgresql.UUID(as_uuid=True), sa.ForeignKey("scenarios.id", ondelete="CASCADE"), nullable=False, unique=True),
        sa.Column("approver_id", postgresql.UUID(as_uuid=True), sa.ForeignKey("users.id", ondelete="RESTRICT"), nullable=False),
        sa.Column("approver_name", sa.String(128), nullable=False),
        sa.Column("decision", sa.String(16), nullable=False),
        sa.Column("reason", sa.Text(), nullable=True),
        sa.Column("override_details", postgresql.JSONB(), nullable=True),
        sa.Column("decided_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.CheckConstraint("decision IN ('approved','rejected','overridden')", name="ck_scenario_approval_decision"),
    )


def downgrade():
    op.drop_table("scenario_approvals")
