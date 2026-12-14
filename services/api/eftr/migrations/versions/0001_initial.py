"""E-FTR'nin ilk PostgreSQL şeması."""

from alembic import op
import sqlalchemy as sa

revision = "0001"
down_revision = None
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        'login_attempts',
        sa.Column('key', sa.String(length=64), nullable=False),
        sa.Column('count', sa.Integer(), nullable=False),
        sa.Column('window_start', sa.String(length=40), nullable=False),
        sa.PrimaryKeyConstraint('key'),
    )
    op.create_table(
        'mutations',
        sa.Column('key', sa.String(length=64), nullable=False),
        sa.Column('digest', sa.String(length=64), nullable=False),
        sa.Column('result', sa.JSON(), nullable=False),
        sa.Column('created_at', sa.String(length=40), nullable=False),
        sa.PrimaryKeyConstraint('key'),
    )
    op.create_table(
        'users',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('email', sa.String(length=254), nullable=False),
        sa.Column('password_hash', sa.Text(), nullable=False),
        sa.Column('name', sa.String(length=100), nullable=False),
        sa.Column('role', sa.String(length=20), nullable=False),
        sa.Column('avatar', sa.String(length=30), nullable=False),
        sa.Column('height_cm', sa.Float(), nullable=True),
        sa.Column('created_at', sa.String(length=40), nullable=False),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('email'),
    )
    op.create_table(
        'audit_entries',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('actor_id', sa.String(length=36), nullable=False),
        sa.Column('entity_id', sa.String(length=36), nullable=False),
        sa.Column('action', sa.String(length=50), nullable=False),
        sa.Column('created_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['actor_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_table(
        'clinics',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('name', sa.String(length=150), nullable=False),
        sa.Column('specialty', sa.String(length=30), nullable=False),
        sa.Column('owner_id', sa.String(length=36), nullable=True),
        sa.Column('invite_hash', sa.String(length=64), nullable=False),
        sa.Column('created_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['owner_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('invite_hash'),
    )
    op.create_table(
        'profile_photos',
        sa.Column('user_id', sa.String(length=36), nullable=False),
        sa.Column('storage_key', sa.String(length=40), nullable=False),
        sa.Column('updated_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['user_id'], ['users.id'], ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('user_id'),
        sa.UniqueConstraint('storage_key'),
    )
    op.create_table(
        'sessions',
        sa.Column('token_hash', sa.String(length=64), nullable=False),
        sa.Column('user_id', sa.String(length=36), nullable=False),
        sa.Column('expires_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['user_id'], ['users.id'], ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('token_hash'),
    )
    op.create_index(op.f('ix_sessions_user_id'), 'sessions', ['user_id'], unique=False)
    op.create_table(
        'care_relationships',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('patient_id', sa.String(length=36), nullable=False),
        sa.Column('expert_id', sa.String(length=36), nullable=False),
        sa.Column('clinic_id', sa.String(length=36), nullable=False),
        sa.Column('status', sa.String(length=20), nullable=False),
        sa.Column('requested_at', sa.String(length=40), nullable=False),
        sa.Column('patient_seen_at', sa.String(length=40), nullable=False),
        sa.Column('expert_seen_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['clinic_id'], ['clinics.id'], ),
        sa.ForeignKeyConstraint(['expert_id'], ['users.id'], ),
        sa.ForeignKeyConstraint(['patient_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('patient_id', 'clinic_id'),
    )
    op.create_index(op.f('ix_care_relationships_expert_id'), 'care_relationships', ['expert_id'], unique=False)
    op.create_index(op.f('ix_care_relationships_patient_id'), 'care_relationships', ['patient_id'], unique=False)
    op.create_table(
        'clinic_foods',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('clinic_id', sa.String(length=36), nullable=False),
        sa.Column('author_id', sa.String(length=36), nullable=False),
        sa.Column('name', sa.String(length=160), nullable=False),
        sa.Column('category', sa.String(length=80), nullable=False),
        sa.Column('nutrients', sa.JSON(), nullable=False),
        sa.Column('recipe', sa.Text(), nullable=False),
        sa.Column('energy_method', sa.String(length=30), nullable=False),
        sa.Column('yield_grams', sa.Float(), nullable=False),
        sa.Column('created_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['author_id'], ['users.id'], ),
        sa.ForeignKeyConstraint(['clinic_id'], ['clinics.id'], ),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_index(op.f('ix_clinic_foods_clinic_id'), 'clinic_foods', ['clinic_id'], unique=False)
    op.create_table(
        'clinic_member_departures',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('clinic_id', sa.String(length=36), nullable=False),
        sa.Column('expert_id', sa.String(length=36), nullable=False),
        sa.Column('actor_id', sa.String(length=36), nullable=False),
        sa.Column('reason', sa.Text(), nullable=False),
        sa.Column('departed_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['actor_id'], ['users.id'], ),
        sa.ForeignKeyConstraint(['clinic_id'], ['clinics.id'], ),
        sa.ForeignKeyConstraint(['expert_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_index(op.f('ix_clinic_member_departures_clinic_id'), 'clinic_member_departures', ['clinic_id'], unique=False)
    op.create_table(
        'clinic_members',
        sa.Column('clinic_id', sa.String(length=36), nullable=False),
        sa.Column('expert_id', sa.String(length=36), nullable=False),
        sa.Column('join_code_hash', sa.String(length=64), nullable=True),
        sa.ForeignKeyConstraint(['clinic_id'], ['clinics.id'], ),
        sa.ForeignKeyConstraint(['expert_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('clinic_id', 'expert_id'),
        sa.UniqueConstraint('join_code_hash'),
    )
    op.create_index(op.f('ix_clinic_members_expert_id'), 'clinic_members', ['expert_id'], unique=False)
    op.create_table(
        'clinic_team_invitations',
        sa.Column('clinic_id', sa.String(length=36), nullable=False),
        sa.Column('email', sa.String(length=254), nullable=False),
        sa.Column('token_hash', sa.String(length=64), nullable=False),
        sa.Column('expires_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['clinic_id'], ['clinics.id'], ),
        sa.PrimaryKeyConstraint('clinic_id', 'email'),
        sa.UniqueConstraint('token_hash'),
    )
    op.create_table(
        'exercise_program_templates',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('clinic_id', sa.String(length=36), nullable=False),
        sa.Column('author_id', sa.String(length=36), nullable=False),
        sa.Column('title', sa.String(length=150), nullable=False),
        sa.Column('search_title', sa.Text(), nullable=False),
        sa.Column('weekdays', sa.JSON(), nullable=False),
        sa.Column('items', sa.JSON(), nullable=False),
        sa.Column('created_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['author_id'], ['users.id'], ),
        sa.ForeignKeyConstraint(['clinic_id'], ['clinics.id'], ),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_index(op.f('ix_exercise_program_templates_clinic_id'), 'exercise_program_templates', ['clinic_id'], unique=False)
    op.create_table(
        'exercises',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('clinic_id', sa.String(length=36), nullable=True),
        sa.Column('name', sa.String(length=150), nullable=False),
        sa.Column('description', sa.Text(), nullable=False),
        sa.Column('source', sa.String(length=150), nullable=False),
        sa.ForeignKeyConstraint(['clinic_id'], ['clinics.id'], ),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_table(
        'expert_invitations',
        sa.Column('token_hash', sa.String(length=64), nullable=False),
        sa.Column('clinic_id', sa.String(length=36), nullable=False),
        sa.Column('email', sa.String(length=254), nullable=False),
        sa.Column('expires_at', sa.String(length=40), nullable=False),
        sa.Column('used', sa.Boolean(), nullable=False),
        sa.ForeignKeyConstraint(['clinic_id'], ['clinics.id'], ),
        sa.PrimaryKeyConstraint('token_hash'),
    )
    op.create_table(
        'library_media',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('clinic_id', sa.String(length=36), nullable=False),
        sa.Column('uploader_id', sa.String(length=36), nullable=False),
        sa.Column('filename', sa.String(length=200), nullable=False),
        sa.Column('mime_type', sa.String(length=80), nullable=False),
        sa.Column('size', sa.Integer(), nullable=False),
        sa.Column('storage_key', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['clinic_id'], ['clinics.id'], ),
        sa.ForeignKeyConstraint(['uploader_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('storage_key'),
    )
    op.create_index(op.f('ix_library_media_clinic_id'), 'library_media', ['clinic_id'], unique=False)
    op.create_table(
        'meal_templates',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('clinic_id', sa.String(length=36), nullable=False),
        sa.Column('author_id', sa.String(length=36), nullable=False),
        sa.Column('title', sa.String(length=150), nullable=False),
        sa.Column('days', sa.JSON(), nullable=False),
        sa.Column('created_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['author_id'], ['users.id'], ),
        sa.ForeignKeyConstraint(['clinic_id'], ['clinics.id'], ),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_index(op.f('ix_meal_templates_clinic_id'), 'meal_templates', ['clinic_id'], unique=False)
    op.create_table(
        'metric_definitions',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('clinic_id', sa.String(length=36), nullable=False),
        sa.Column('name', sa.String(length=150), nullable=False),
        sa.Column('unit', sa.String(length=25), nullable=False),
        sa.Column('body_area', sa.String(length=80), nullable=False),
        sa.Column('side', sa.String(length=20), nullable=False),
        sa.Column('minimum', sa.Float(), nullable=True),
        sa.Column('maximum', sa.Float(), nullable=True),
        sa.ForeignKeyConstraint(['clinic_id'], ['clinics.id'], ),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_index(op.f('ix_metric_definitions_clinic_id'), 'metric_definitions', ['clinic_id'], unique=False)
    op.create_table(
        'assessments',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('relationship_id', sa.String(length=36), nullable=False),
        sa.Column('expert_id', sa.String(length=36), nullable=False),
        sa.Column('occurred_at', sa.String(length=40), nullable=False),
        sa.Column('values', sa.JSON(), nullable=False),
        sa.Column('shared_note', sa.Text(), nullable=False),
        sa.Column('private_note', sa.Text(), nullable=False),
        sa.Column('diagnosis', sa.Text(), nullable=False),
        sa.Column('created_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['expert_id'], ['users.id'], ),
        sa.ForeignKeyConstraint(['relationship_id'], ['care_relationships.id'], ),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_index(op.f('ix_assessments_relationship_id'), 'assessments', ['relationship_id'], unique=False)
    op.create_table(
        'attachments',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('relationship_id', sa.String(length=36), nullable=False),
        sa.Column('uploader_id', sa.String(length=36), nullable=False),
        sa.Column('filename', sa.String(length=200), nullable=False),
        sa.Column('mime_type', sa.String(length=80), nullable=False),
        sa.Column('size', sa.Integer(), nullable=False),
        sa.Column('storage_key', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['relationship_id'], ['care_relationships.id'], ),
        sa.ForeignKeyConstraint(['uploader_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('storage_key'),
    )
    op.create_index(op.f('ix_attachments_relationship_id'), 'attachments', ['relationship_id'], unique=False)
    op.create_table(
        'care_state_events',
        sa.Column('relationship_id', sa.String(length=36), nullable=False),
        sa.Column('revision', sa.Integer(), nullable=False),
        sa.Column('expert_id', sa.String(length=36), nullable=False),
        sa.Column('status', sa.String(length=20), nullable=False),
        sa.Column('reason', sa.Text(), nullable=False),
        sa.Column('changed_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['expert_id'], ['users.id'], ),
        sa.ForeignKeyConstraint(['relationship_id'], ['care_relationships.id'], ),
        sa.PrimaryKeyConstraint('relationship_id', 'revision'),
    )
    op.create_table(
        'care_transfers',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('relationship_id', sa.String(length=36), nullable=False),
        sa.Column('source_id', sa.String(length=36), nullable=False),
        sa.Column('target_id', sa.String(length=36), nullable=False),
        sa.Column('status', sa.String(length=24), nullable=False),
        sa.Column('open_slot', sa.Integer(), nullable=True),
        sa.Column('patient_accepted_at', sa.String(length=40), nullable=True),
        sa.Column('resolved_at', sa.String(length=40), nullable=True),
        sa.Column('resolved_by', sa.String(length=36), nullable=True),
        sa.Column('created_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['relationship_id'], ['care_relationships.id'], ),
        sa.ForeignKeyConstraint(['resolved_by'], ['users.id'], ),
        sa.ForeignKeyConstraint(['source_id'], ['users.id'], ),
        sa.ForeignKeyConstraint(['target_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('relationship_id', 'open_slot'),
    )
    op.create_index(op.f('ix_care_transfers_relationship_id'), 'care_transfers', ['relationship_id'], unique=False)
    op.create_index(op.f('ix_care_transfers_source_id'), 'care_transfers', ['source_id'], unique=False)
    op.create_index(op.f('ix_care_transfers_target_id'), 'care_transfers', ['target_id'], unique=False)
    op.create_table(
        'exercise_media',
        sa.Column('exercise_id', sa.String(length=36), nullable=False),
        sa.Column('media_id', sa.String(length=36), nullable=False),
        sa.ForeignKeyConstraint(['exercise_id'], ['exercises.id'], ),
        sa.ForeignKeyConstraint(['media_id'], ['library_media.id'], ),
        sa.PrimaryKeyConstraint('exercise_id'),
    )
    op.create_table(
        'exercise_resources',
        sa.Column('exercise_id', sa.String(length=36), nullable=False),
        sa.Column('video_url', sa.String(length=300), nullable=False),
        sa.ForeignKeyConstraint(['exercise_id'], ['exercises.id'], ),
        sa.PrimaryKeyConstraint('exercise_id'),
    )
    op.create_table(
        'nutrition_plans',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('relationship_id', sa.String(length=36), nullable=False),
        sa.Column('title', sa.String(length=150), nullable=False),
        sa.Column('week_start', sa.String(length=10), nullable=False),
        sa.Column('days', sa.JSON(), nullable=False),
        sa.Column('energy', sa.JSON(), nullable=True),
        sa.Column('revision', sa.Integer(), nullable=False),
        sa.Column('created_at', sa.String(length=40), nullable=False),
        sa.Column('updated_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['relationship_id'], ['care_relationships.id'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('relationship_id', 'week_start'),
    )
    op.create_index(op.f('ix_nutrition_plans_relationship_id'), 'nutrition_plans', ['relationship_id'], unique=False)
    op.create_table(
        'programs',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('relationship_id', sa.String(length=36), nullable=False),
        sa.Column('title', sa.String(length=150), nullable=False),
        sa.Column('kind', sa.String(length=20), nullable=False),
        sa.Column('starts_on', sa.String(length=10), nullable=False),
        sa.Column('ends_on', sa.String(length=10), nullable=True),
        sa.Column('weekdays', sa.JSON(), nullable=False),
        sa.Column('items', sa.JSON(), nullable=False),
        sa.Column('note', sa.Text(), nullable=False),
        sa.Column('revision', sa.Integer(), nullable=False),
        sa.Column('active', sa.Boolean(), nullable=False),
        sa.Column('created_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['relationship_id'], ['care_relationships.id'], ),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_index(op.f('ix_programs_relationship_id'), 'programs', ['relationship_id'], unique=False)
    op.create_table(
        'assessment_corrections',
        sa.Column('assessment_id', sa.String(length=36), nullable=False),
        sa.Column('revision', sa.Integer(), nullable=False),
        sa.Column('expert_id', sa.String(length=36), nullable=False),
        sa.Column('reason', sa.Text(), nullable=False),
        sa.Column('previous', sa.JSON(), nullable=False),
        sa.Column('corrected_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['assessment_id'], ['assessments.id'], ),
        sa.ForeignKeyConstraint(['expert_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('assessment_id', 'revision'),
    )
    op.create_table(
        'completions',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('program_id', sa.String(length=36), nullable=False),
        sa.Column('relationship_id', sa.String(length=36), nullable=False),
        sa.Column('scheduled_on', sa.String(length=10), nullable=False),
        sa.Column('item_id', sa.String(length=36), nullable=False),
        sa.Column('program_revision', sa.Integer(), nullable=False),
        sa.Column('state', sa.String(length=20), nullable=False),
        sa.Column('pain', sa.Integer(), nullable=True),
        sa.Column('body_area', sa.String(length=80), nullable=False),
        sa.Column('note', sa.Text(), nullable=False),
        sa.Column('revision', sa.Integer(), nullable=False),
        sa.Column('updated_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['program_id'], ['programs.id'], ),
        sa.ForeignKeyConstraint(['relationship_id'], ['care_relationships.id'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('program_id', 'scheduled_on', 'item_id'),
    )
    op.create_index(op.f('ix_completions_relationship_id'), 'completions', ['relationship_id'], unique=False)
    op.create_table(
        'messages',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('relationship_id', sa.String(length=36), nullable=False),
        sa.Column('sender_id', sa.String(length=36), nullable=False),
        sa.Column('body', sa.Text(), nullable=False),
        sa.Column('attachment_id', sa.String(length=36), nullable=True),
        sa.Column('created_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['attachment_id'], ['attachments.id'], ),
        sa.ForeignKeyConstraint(['relationship_id'], ['care_relationships.id'], ),
        sa.ForeignKeyConstraint(['sender_id'], ['users.id'], ),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_index(op.f('ix_messages_relationship_id'), 'messages', ['relationship_id'], unique=False)
    op.create_table(
        'nutrition_revisions',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('plan_id', sa.String(length=36), nullable=False),
        sa.Column('revision', sa.Integer(), nullable=False),
        sa.Column('content', sa.JSON(), nullable=False),
        sa.ForeignKeyConstraint(['plan_id'], ['nutrition_plans.id'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('plan_id', 'revision'),
    )
    op.create_table(
        'program_revisions',
        sa.Column('id', sa.String(length=36), nullable=False),
        sa.Column('program_id', sa.String(length=36), nullable=False),
        sa.Column('revision', sa.Integer(), nullable=False),
        sa.Column('content', sa.JSON(), nullable=False),
        sa.Column('changed_at', sa.String(length=40), nullable=False),
        sa.ForeignKeyConstraint(['program_id'], ['programs.id'], ),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('program_id', 'revision'),
    )


def downgrade():
    raise NotImplementedError("İlk şemadan dönüş için yedeği geri yükleyin.")
