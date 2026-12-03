import 'package:flutter/material.dart';

import '../theme.dart';

/// 개인정보 및 저작권 안내 — REQ-035 ⑧, 웹 /privacy와 동일 카드형 UI
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const _cards = [
    _PolicyCard(
      chip: 'PRIVACY',
      chipColor: Color(0xFF2563EB),
      chipBg: Color(0xFFEFF6FF),
      title: '전화번호·이메일·주소를 수집하지 않아요',
      body: '회원가입 없이 닉네임만으로 이용합니다. 입력한 정보는 초대장 표시와 참석 집계 외에는 사용되지 않습니다.',
    ),
    _PolicyCard(
      chip: 'SECURITY',
      chipColor: Color(0xFF059669),
      chipBg: Color(0xFFECFDF5),
      title: '서버 관리자도 원본 사진을 볼 수 없어요',
      body: '사진은 업로드 즉시 기기에서 암호화됩니다. 링크와 함께 전달된 키를 가진 지인만 복호화해서 볼 수 있습니다.',
    ),
    _PolicyCard(
      chip: 'COPYRIGHT',
      chipColor: Color(0xFF7C3AED),
      chipBg: Color(0xFFF5F3FF),
      title: '저작권은 작성자에게, 도용은 워터마크로 차단',
      body: '사진·글의 저작권과 초상권은 작성자에게 있습니다. 모든 사진에는 모임 이름 워터마크가 자동 삽입됩니다.',
    ),
    _PolicyCard(
      chip: 'CONTROL',
      chipColor: Color(0xFFEA580C),
      chipBg: Color(0xFFFFF7ED),
      title: '원할 때 언제든 서버에서 영구 삭제돼요',
      body: '내가 만든/받은 초대장만 내 기기에 보관됩니다. 삭제하면 서버의 초대장과 응답이 즉시 파기됩니다.',
    ),
  ];

  static const _details = [
    (
      '카카오톡 미리보기(썸네일) 이미지 처리 안내',
      '비공개 사진이 있는 초대장은 카카오톡에 일러스트 이미지만 표시됩니다. \'미리보기 포함\'을 선택한 경우에만 픽셀화+워터마크 이미지가 전송되며, 원본 사진은 어떤 경우에도 전송되지 않습니다. 단, 카카오톡 서버는 전송된 이미지를 일정 기간 캐싱할 수 있어 즉시 삭제가 보장되지 않습니다.',
    ),
    (
      '앱 삭제 및 기기 변경 시 관리 권한 안내',
      '초대장 관리 권한(암호화 키, 관리자 토큰)은 기기 로컬에만 보관됩니다. 앱을 삭제하거나 기기를 변경하면 해당 기기의 관리 권한이 소멸할 수 있습니다. 소중한 초대장은 키 백업/복구 기능을 이용해주세요.',
    ),
    (
      '타인 초상권 및 저작권 침해 금지 의무',
      '초대장에 포함된 사진·글은 작성자 본인의 저작물이어야 합니다. 타인의 얼굴·저작물이 포함된 콘텐츠를 올리는 것은 관련 법령 위반이며, 피해 발생 시 작성자 책임입니다.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('개인정보 및 저작권 안내')),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          // 히어로
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFEFF6FF), Colors.white],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('🔒', style: TextStyle(fontSize: 44)),
                const SizedBox(height: 12),
                const Text(
                  '소중한 사진과 개인정보,\n오직 초대받은 분만 볼 수 있어요',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    height: 1.35,
                    color: kInk,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '안심 모바일 초대장은 불필요한 개인정보를 묻지 않으며,\n최고 수준의 암호화 기술로 프라이버시를 지킵니다.',
                  style: TextStyle(fontSize: 13, height: 1.6, color: kSubText),
                ),
              ],
            ),
          ),
          // 정책 카드 4종
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Column(
              children: [
                for (final c in _cards) ...[
                  _PolicyCardWidget(card: c),
                  const SizedBox(height: 14),
                ],
              ],
            ),
          ),
          // 상세 아코디언
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '자세히 알아보기',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: kSubText,
                  ),
                ),
                const SizedBox(height: 10),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < _details.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: kLine),
                        ExpansionTile(
                          tilePadding:
                              const EdgeInsets.symmetric(horizontal: 16),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            16,
                            0,
                            16,
                            14,
                          ),
                          title: Text(
                            _details[i].$1,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _details[i].$2,
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.6,
                                  color: kSubText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: FilledButton(
            style: primaryButtonStyle().copyWith(
              backgroundColor: WidgetStatePropertyAll(
                const Color(0xFF2563EB),
              ),
              foregroundColor: const WidgetStatePropertyAll(Colors.white),
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('확인했습니다'),
          ),
        ),
      ),
    );
  }
}

class _PolicyCard {
  const _PolicyCard({
    required this.chip,
    required this.chipColor,
    required this.chipBg,
    required this.title,
    required this.body,
  });

  final String chip;
  final Color chipColor;
  final Color chipBg;
  final String title;
  final String body;
}

class _PolicyCardWidget extends StatelessWidget {
  const _PolicyCardWidget({required this.card});

  final _PolicyCard card;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: card.chipBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              card.chip,
              style: TextStyle(
                color: card.chipColor,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            card.title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              height: 1.4,
              color: kInk,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            card.body,
            style: const TextStyle(fontSize: 13, height: 1.55, color: kSubText),
          ),
        ],
      ),
    );
  }
}
