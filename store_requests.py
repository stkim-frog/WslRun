import relate

DB_PATH = "/home/rocky/orca/WslRun/requests.rl"

db = relate.connect(DB_PATH)
db.execute("CREATE CONSTRAINT request_id IF NOT EXISTS FOR (r:Request) REQUIRE r.id IS UNIQUE")

requests = [
    {
        "id": "REQ-001",
        "section": "서비스 기획",
        "content": "오프라인 모임/파티 초대장을 카카오톡으로 보내는 서비스 제작",
        "date": "2026-11-30",
        "requester": "rocky",
        "assignee": "Devin",
        "extra_info": "카카오 공유하기 SDK 방식, 모바일 우선 웹/PWA, Supabase 백엔드 검토, 기획/설계 단계",
    },
    {
        "id": "REQ-002",
        "section": "기능 요구사항",
        "content": "모임 인원 수 제한 + 참석 버튼 클릭 시 잔여 참석 가능 인원 감소",
        "date": "2026-11-30",
        "requester": "rocky",
        "assignee": "Devin",
        "extra_info": "invitation.capacity 정원 필드, response.status(attend/decline/maybe), 동시 클릭 race condition 방지를 위한 트랜잭션/조건부 UPDATE 필요, 마감 시 버튼 비활성화",
    },
    {
        "id": "REQ-003",
        "section": "문서화",
        "content": "요청사항을 .rl 그래프 DB에 저장하고 decision.md에 한 줄 요약 연결",
        "date": "2026-11-30",
        "requester": "rocky",
        "assignee": "Devin",
        "extra_info": "저장소: /home/rocky/orca/WslRun/requests.rl, 요약본: Obsidian Vault_Root/30_Projects/WslRun/decision.md",
    },
]

for r in requests:
    db.execute(
        """CREATE (r:Request {
            id: $id, section: $section, content: $content, date: $date,
            requester: $requester, assignee: $assignee, extra_info: $extra_info
        })""",
        r,
    )

cur = db.execute("MATCH (r:Request) RETURN r.id AS id, r.section AS section ORDER BY r.id")
for row in cur:
    print(row["id"], "-", row["section"])

db.close()
print("saved:", DB_PATH)
