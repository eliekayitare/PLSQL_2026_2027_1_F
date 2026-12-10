"""Automatically retrieve flight CSV files from Gmail and register them in Oracle.
All flight data processing and business rules are handled by PL/SQL.
"""

# Import required libraries
import email
from email import policy
import imaplib
import json
import logging
import os
from pathlib import Path
import re
import time
from datetime import datetime, timezone

import oracledb
from dotenv import load_dotenv

# Load configuration and initialize logging
load_dotenv()
LOG = logging.getLogger('flight_intake')


# Retrieve and validate required environment variables
def required(name):
    value = os.getenv(name)
    if not value:
        raise RuntimeError(f'Set {name} in your environment or .env')
    return value


# Validate IMAP server responses
def check(result):
    status, data = result
    if status != 'OK':
        raise RuntimeError(f'IMAP request failed: {status} {data}')
    return data


# Save files safely to prevent incomplete CSV files
def write_atomic(path, payload):
    temp = path.with_name(path.name + '.part')
    with temp.open('wb') as output:
        output.write(payload)
        output.flush()
        os.fsync(output.fileno())
    os.replace(temp, path)


# Save email processing progress for future executions
def save_state(path, state):
    write_atomic(path, json.dumps(state).encode('utf-8'))


# Search Gmail using IMAP criteria
def search(mail, *criteria):
    data = check(mail.uid('search', None, *criteria))
    return [int(uid) for uid in data[0].split()] if data and data[0] else []


# Match flight email subjects with changing timestamps
def matches_subject(mail, uid, subject):
    data = check(mail.uid(
        'fetch', str(uid), '(BODY.PEEK[HEADER.FIELDS (SUBJECT)])'
    ))
    parts = [part for part in data if isinstance(part, tuple)]

    if not parts:
        raise RuntimeError(f'No subject header for UID {uid}')

    msg = email.message_from_bytes(parts[0][1], policy=policy.default)

    return str(msg.get('Subject', '')).strip().casefold().startswith(
        subject.strip().casefold()
    )


# Download a flight CSV attachment and register it in Oracle
def hand_off(mail, uid, validity, folder, subject):

    # Retrieve the email without marking it as read
    data = check(mail.uid('fetch', str(uid), '(BODY.PEEK[] INTERNALDATE)'))
    parts = [part for part in data if isinstance(part, tuple)]

    if not parts:
        raise RuntimeError(f'No message payload for UID {uid}')

    meta, body = parts[0]

    # Extract the email received date and convert it to UTC
    metadata = b' '.join([meta] + [part for part in data if isinstance(part, bytes)])
    match = re.search(rb'INTERNALDATE "([^\"]+)"', metadata)

    if not match:
        raise RuntimeError(f'No INTERNALDATE for UID {uid}')

    received = datetime.strptime(
        match.group(1).decode('ascii').strip(),
        '%d-%b-%Y %H:%M:%S %z'
    ).astimezone(timezone.utc)

    # Verify that the email belongs to the flight feed
    msg = email.message_from_bytes(body, policy=policy.default)

    if not str(msg.get('Subject', '')).strip().casefold().startswith(
        subject.strip().casefold()
    ):
        LOG.info('Ignoring unmatched subject for UID %s', uid)
        return

    # Select flight CSV attachments and ignore other files
    attachments = [
        part for part in msg.walk()
        if (part.get_filename() or '').lower().startswith('flight_schedule_')
        and (part.get_filename() or '').lower().endswith('.csv')
    ]

    if len(attachments) != 1:
        raise RuntimeError(
            f'Expected one flight CSV attachment for UID {uid}, found {len(attachments)}'
        )

    payload = attachments[0].get_payload(decode=True)

    if payload is None:
        raise RuntimeError(f'Cannot decode CSV for UID {uid}')

    # Generate a unique filename and save the attachment
    filename = f'flights_{received:%Y%m%d_%H%M%S}_{validity}_{uid}.csv'
    target = folder / filename

    if target.exists():
        if target.read_bytes() != payload:
            raise RuntimeError(f'Existing file differs: {filename}')
    else:
        write_atomic(target, payload)

    # Identify the email and Oracle registration procedure
    message_id = str(
        msg.get('Message-ID') or f'{required("IMAP_USER")}:{validity}:{uid}'
    ).strip()

    procedure = os.getenv(
        'INTAKE_PROCEDURE', 'FLIGHT_OWNER.INTAKE_API.REGISTER_FILE'
    )

    # Connect to Oracle and register the downloaded file
    with oracledb.connect(
        user=required('INTAKE_DB_USER'),
        password=required('INTAKE_DB_PASSWORD'),
        dsn=required('ORACLE_DSN')
    ) as conn:

        with conn.cursor() as cur:
            try:
                cur.callproc(
                    procedure,
                    [filename, message_id, received.replace(tzinfo=None)]
                )
                conn.commit()
                LOG.info('Registered %s', filename)

            # Handle duplicate registrations and database errors
            except oracledb.DatabaseError as exc:
                conn.rollback()
                if exc.args[0].code != 20001:
                    raise
                LOG.info('Already registered: %s', filename)

    # Mark the email as read after successful registration
    check(mail.uid('store', str(uid), '+FLAGS.SILENT', '(\\Seen)'))


# Connect to Gmail and check for new flight emails
def poll():

    # Retrieve email and file storage configuration
    subject = required('FLIGHT_SUBJECT')
    subject_query = '"' + subject.replace('\\', '\\\\').replace('"', '\\"') + '"'
    folder = Path(required('FLIGHT_INBOX'))

    if not folder.is_dir():
        raise RuntimeError(f'Oracle shared inbox directory does not exist: {folder}')

    state_path = Path(os.getenv('INTAKE_STATE', '.intake_state.json'))

    # Establish a secure IMAP connection to Gmail
    with imaplib.IMAP4_SSL('imap.gmail.com', 993, timeout=60) as mail:

        check(mail.login(
            required('IMAP_USER'),
            required('IMAP_APP_PASSWORD')
        ))

        check(mail.select('INBOX'))

        # Retrieve the mailbox identifier generation
        validity_data = mail.response('UIDVALIDITY')[1]

        if not validity_data or validity_data[0] is None:
            raise RuntimeError('Server did not return UIDVALIDITY')

        validity = int(validity_data[0])

        # Restore previous email processing progress
        if state_path.exists():
            state = json.loads(state_path.read_text())

            if state['uidvalidity'] != validity:
                raise RuntimeError(
                    'Mailbox UIDVALIDITY changed; inspect state before resetting it'
                )

        # On first execution, start with the latest matching email
        else:
            matches = search(mail, 'SUBJECT', subject_query)

            latest = next(
                (uid for uid in sorted(matches, reverse=True)
                 if matches_subject(mail, uid, subject)),
                0
            )

            state = {
                'uidvalidity': validity,
                'high_water': max(0, latest - 1),
                'bootstrap': latest or None
            }

            save_state(state_path, state)

        # Search for new unread flight emails
        uids = set(search(
            mail, 'UNSEEN', 'SUBJECT', subject_query,
            'UID', f"{state['high_water'] + 1}:*"
        ))

        uids = {uid for uid in uids if uid > state['high_water']}

        if state['bootstrap']:
            uids.add(state['bootstrap'])

        # Process emails in order and save progress
        blocked = False

        for uid in sorted(uids):
            try:
                hand_off(mail, uid, validity, folder, subject)

                if uid == state['bootstrap']:
                    state['bootstrap'] = None

                if not blocked:
                    state['high_water'] = uid

                save_state(state_path, state)

            # Log failed emails and retain them for retry
            except Exception:
                blocked = True
                LOG.exception(
                    'UID %s failed; retaining it for retry, continuing with other messages',
                    uid
                )


# Run the email retrieval process continuously every 3 minutes
def main():
    logging.basicConfig(
        level=logging.INFO,
        format='%(asctime)s %(levelname)s %(message)s'
    )

    while True:
        try:
            poll()
        except Exception:
            LOG.exception('Inbox poll failed')

        time.sleep(180)


# Start the application
if __name__ == '__main__':
    main()