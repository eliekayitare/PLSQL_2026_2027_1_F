"""Ask the AI: football questions in plain English, answered from the database.

The Phase 10 assistant, unchanged: the local model (Ollama, on this PC)
writes ONE SELECT, the guard checks it, it runs as AI_READER - who can read
the V_AI_* football views only - in a READ ONLY transaction, and the answer
uses only the rows returned. The SQL and the rows are shown under every
answer, so the user can check what it is based on.
"""

import logging
from pathlib import Path

import streamlit as st

from ai import assistant
from webapp import session

EXAMPLES = [
    "Who won the Premier League in 2015/16?",
    "Top 5 scorers in the Premier League in 2023/24",
    "Which referee gives the most yellow cards per match?",
    "What is the home win percentage in La Liga in 2022/23?",
]

user = session.current_user()

# the same log file as the command-line assistant (git-ignored): every question, its SQL, who asked
log = logging.getLogger("ai_assistant")
if not log.handlers:
    (Path(__file__).resolve().parent.parent / "logs").mkdir(exist_ok=True)
    handler = logging.FileHandler(Path(__file__).resolve().parent.parent / "logs" / "ai_assistant.log",
                                  encoding="utf-8")
    handler.setFormatter(logging.Formatter("%(asctime)s %(message)s"))
    log.addHandler(handler)
    log.setLevel(logging.INFO)

st.caption("Runs entirely on this computer (model "
           f"`{assistant.MODEL}` through Ollama). It can only **read** football statistics: "
           "results, league tables, form, home advantage, referees, discipline and Premier League players. "
           "It cannot see users, medical data or audit logs, and cannot change anything.")

problem = assistant.availability()
if problem:
    st.error(problem, icon=":material/cloud_off:")

history: list[assistant.Answer] = st.session_state.setdefault("ai_history", [])


def show(a: assistant.Answer) -> None:
    with st.chat_message("user"):
        st.markdown(a.question)
    with st.chat_message("assistant"):
        if a.refused:
            st.warning(a.answer, icon=":material/shield:")
        elif a.error:
            st.error(a.answer, icon=":material/error:")
        else:
            st.markdown(a.answer)
        if a.sql:
            with st.expander(f"How I got this · {len(a.rows)} row(s) · {a.seconds:.0f} s", icon=":material/code:"):
                st.code(a.sql, language="sql", wrap_lines=True)
                if a.rows:
                    st.dataframe(dict(zip(a.columns, zip(*a.rows))), hide_index=True,
                                 alt="Rows the answer is based on")


for past in history:
    show(past)


def _picked() -> None:
    """An example was clicked: ask it once, and clear the choice."""
    st.session_state["ai_pending"] = st.session_state.get("ai_example")
    st.session_state["ai_example"] = None


if not history:
    st.pills("Try one", EXAMPLES, key="ai_example", label_visibility="collapsed", on_change=_picked)
else:
    st.button("Clear the conversation", icon=":material/delete_sweep:", key="ai_clear",
              on_click=lambda: st.session_state.pop("ai_history", None))

question = (st.chat_input("Ask a football question", key="ai_question", disabled=bool(problem))
            or st.session_state.pop("ai_pending", None))
if question and not problem:
    with st.spinner("Thinking on this computer... (often 10-40 seconds)"):
        answer = assistant.ask(question.strip())
    log.info("app user=%s asked %r (refused=%s, error=%s)", user.username if user else "?", question,
             answer.refused, answer.error)
    history.append(answer)
    st.rerun()
