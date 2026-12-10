# AI-Assisted Incident Management System

A web app that digitises the full incident lifecycle of a network operations unit, from the moment an alert is received until it is resolved and verified, with an LLM suggesting how to triage each alert.

Built as a graduation thesis project at the National Economics University (Management Information Systems).

**Live demo:** https://quanlysuco-attt.vercel.app

## Problem

During my internship at the Digital Transformation Center of VNPT-Net, I saw that incidents were handled through scattered tickets and manual coordination. Information did not flow well between steps or between teams, and there was no single place to follow an incident from start to finish.

This project brings that workflow into one system: clear roles, a full history for every incident, and automatic SLA tracking.

## Screenshots

**Admin dashboard**
<img width="1920" height="877" alt="image" src="https://github.com/user-attachments/assets/06b8aa1b-b83a-42e3-94f2-eec4ca542e17" />


On an incoming alert, AI provides suggestions.
<img width="1920" height="877" alt="image" src="https://github.com/user-attachments/assets/6b187332-b0df-4ffd-ad3b-2af0fa4b70b1" />


**Ticket detail**
<img width="1920" height="873" alt="image" src="https://github.com/user-attachments/assets/8b849b1c-1849-4758-82f7-1f591e0c518e" />


**Handler view**
<img width="1920" height="917" alt="image" src="https://github.com/user-attachments/assets/69ecf8d2-efde-437b-9219-cee52c65276d" />
<img width="1919" height="915" alt="image" src="https://github.com/user-attachments/assets/11beef69-5f68-430a-9ed4-bb9e092cc31e" />

## Key Features

- **Alert intake:** registered network devices send alerts through an API endpoint into a queue. Duplicate alerts (same source system and event ID) are rejected automatically.
- **AI-assisted triage:** an LLM suggests whether each alert is a real incident, which incident category it belongs to and which handling direction to take. The Admin makes the final decision.
- **Verification with field units:** when an alert is unclear, the Admin can send a verification request to the responsible unit before deciding.
- **Ticket and task assignment:** a confirmed incident becomes a ticket (one ticket per alert), split into tasks assigned to individual handlers.
- **Review loop:** handlers submit results with attachments; the Admin marks each task as passed or failed, and the ticket can only be closed when every task has passed.
- **SLA monitoring:** a scheduled workflow flags tickets that exceed their time limit.
- **Dashboards:** a company-wide view for the Admin and Viewer, and a personal performance view for each handler.
- **Audit trail:** every change records who did what and when.

## AI-Assisted Triage

When a new alert arrives, an n8n workflow sends its details to an LLM (`openai/gpt-oss-120b` on Groq) and gets back:

- a **verdict**: real incident or false alarm;
- a **suggested incident category**;
- a **handling direction**: `ONSITE` (a technician must go to the site), `SYSTEM` (fixed remotely from the office) or `NONE` (no action needed, e.g. a false alarm);
- a confidence score and a short explanation.

The response is forced into a fixed JSON schema, so the output can always be stored and displayed reliably. The suggestion is shown to the Admin, who can accept or reject it. Assigning departments and handlers always stays with the Admin.

The AI supports decisions; it does not make them. Network incidents carry operational risk, so a human remains responsible for every classification (human-in-the-loop design).

**Evaluation (prompt v2, 40 labelled synthetic alerts):**

| Metric | Result |
|--------|--------|
| Valid response returned | 39 / 40 |
| Verdict matches label | 32 / 39 (82%) |
| Correct category, on real incidents | 17 / 20 (85%) |
| Correct handling direction | 16 / 39 (41%) |

Handling direction is the weakest point, which is why the final decision is always left to the Admin.

## Workflow

<img width="1488" height="572" alt="image" src="https://github.com/user-attachments/assets/71fd9bd6-2bb5-4a5b-93bc-94646074443f" />

Alert received → AI suggestion → (optional) verification with the field unit → Admin decision → ticket created → tasks assigned → handlers submit results → Admin review → ticket closed.

- **Alert status:** `NEW` → `Verifying` → `Ticket_Created` or `Closed_False`
- **Ticket status:** `Assigned` → `Pending Review` → `Closed` (a failed review sends the task back to the handler)

## Roles & Permissions

| Role | Permissions |
|------|-------------|
| Admin | Reviews alerts and AI suggestions, requests verification, creates tickets, assigns and reviews tasks, manages devices and user accounts, views all dashboards |
| Handler | Views and works on their own assigned tasks, submits results with attachments, tracks their own performance |
| Viewer | Read-only access to all tickets and the company-wide dashboard; cannot see raw unverified alerts or make any changes |

Permissions are enforced in the database with PostgreSQL Row-Level Security, not only in the UI.

## Tech Stack

| Layer | Technology | Used for |
|-------|------------|----------|
| Database & backend | Supabase (PostgreSQL) | Data storage, Row-Level Security, 8 Edge Functions for the core business logic |
| Authentication | Supabase Auth | Email login, invite-based account creation |
| Automation | n8n (self-hosted) | Scheduled SLA monitoring and the AI triage workflow |
| AI | Groq API (`openai/gpt-oss-120b`) | Suggesting verdict, incident category and handling direction |
| Frontend | Next.js | Web interface and role-based dashboards |
| Hosting | Vercel | Deploying the web app |

**Edge Functions:** `incidents-ingest`, `respond-verification`, `create-ticket`, `reassign-task`, `submit-task`, `review-task`, `upload-attachment`, `create-handler-account`.

## Scope & Limitations

- Built for academic purposes as a graduation thesis; not used in production.
- All alerts in the system are simulated, based on real process documentation. Only synthetic data is sent to the LLM.
- Alerts are only accepted from registered devices.
- The alert queue is not real-time; it is refreshed periodically by polling.
- The n8n workflows are self-hosted, so SLA checks and AI suggestions only run while the n8n instance is running.

## Author

**Do Thi Thanh Binh**
Management Information Systems, National Economics University, Vietnam
[LinkedIn](https://www.linkedin.com/in/binh-do-thi-thanh-b171aa328/) · dothithanhbinh.work@gmail.com
