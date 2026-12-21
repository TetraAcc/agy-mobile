import 'package:agy_remote/features/hub/hub_controller.dart';
import 'package:agy_remote/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('extractComposerDraftFromMessage restores clean text and deduplicates inline + media attachments safely', () {
    const msg = AgentMessage(
      stepIndex: 4,
      source: 'USER',
      msgType: 'USER_INPUT',
      status: 'DONE',
      content: '[用户上传图片: C:\\Users\\demo\\pic.png]\n[用户上传文件: C:\\Users\\demo\\doc.pdf]\n\n请帮我检查这张截图和文档',
      thinking: '',
      toolCalls: [],
      timestamp: '',
      media: [
        MediaAttachment(
          mimeType: 'image/png',
          uri: 'file:///C:/Users/demo/pic.png',
          filename: 'pic.png',
        ),
        MediaAttachment(
          mimeType: 'image/webp',
          uri: 'file:///C:/Users/demo/ide_extra.webp',
          filename: 'ide_extra.webp',
        ),
      ],
    );

    final draft = extractComposerDraftFromMessage(msg);
    expect(draft.text, '请帮我检查这张截图和文档');
    expect(draft.attachments.length, 3);

    expect(draft.attachments[0].filename, 'pic.png');
    expect(draft.attachments[0].isImage, isTrue);
    expect(draft.attachments[0].absPath, r'C:\Users\demo\pic.png');
    expect(draft.attachments[0].serverPath, isNull);
    expect(draft.attachments[0].isUploading, isFalse);

    expect(draft.attachments[1].filename, 'doc.pdf');
    expect(draft.attachments[1].isImage, isFalse);
    expect(draft.attachments[1].absPath, r'C:\Users\demo\doc.pdf');
    expect(draft.attachments[1].serverPath, isNull);

    expect(draft.attachments[2].filename, 'ide_extra.webp');
    expect(draft.attachments[2].isImage, isTrue);
    expect(draft.attachments[2].absPath, 'C:/Users/demo/ide_extra.webp');
    expect(draft.attachments[2].serverPath, isNull);
  });

  test('extractComposerDraftFromMessage preserves Unix file:// paths without stripping root slash', () {
    const msg = AgentMessage(
      stepIndex: 2,
      source: 'USER',
      msgType: 'USER_INPUT',
      status: 'DONE',
      content: '查看附件',
      thinking: '',
      toolCalls: [],
      timestamp: '',
      media: [
        MediaAttachment(
          mimeType: 'image/png',
          uri: 'file:///home/deck/img%201.png',
          filename: 'img 1.png',
        ),
      ],
    );

    final draft = extractComposerDraftFromMessage(msg);
    expect(draft.text, '查看附件');
    expect(draft.attachments.length, 1);
    expect(draft.attachments[0].absPath, '/home/deck/img 1.png');
    expect(draft.attachments[0].isImage, isTrue);
    expect(draft.attachments[0].serverPath, isNull);
  });
}
