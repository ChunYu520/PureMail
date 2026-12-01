import { MailItem } from '../model/MailModels';

export class AiTodo {
  text: string = '';
  mailId: string = '';
  fromName: string = '';
}

export class AiInsight {
  summary: string = '';
  todos: AiTodo[] = [];
}

export class MailAi {
  private static readonly ACTION_WORDS: string[] =
    ['请', '需要', '需', '务必', '截止', '回复', '确认', '缴纳', '缴费', '报名', '审核', '付款', '提交', '补填',
      '接龙', 'please', 'required', 'action required', 'reply', 'confirm', 'payment', 'pay by', 'register', 'deadline',
      'submit', 'invoice'];
  private static readonly DATE_RE: RegExp =
    /(今天|明天|后天|本周|下周|周末|周[一二三四五六日天]|\d+\s*月\s*\d+\s*日|\d+\s*天内|today|tomorrow|by\s+(monday|tuesday|wednesday|thursday|friday|\d{1,2})|\d{1,2}[/-]\d{1,2})/i;
  private static readonly MONEY_RE: RegExp = /((\$|€|£|¥)\s*\d+(\.\d+)?|\d+(\.\d+)?\s*(元|USD|EUR|GBP|CNY))/i;

  private static sentences(body: string): string[] {
    const rough: string[] = body.split(/[。！？!?\.\n；;]+/);
    const result: string[] = [];
    for (let i = 0; i < rough.length; i++) {
      const s: string = rough[i].trim();
      if (s.length >= 6) {
        result.push(s);
      }
    }
    return result;
  }

  private static score(s: string): number {
    let sc: number = 0;
    for (let i = 0; i < MailAi.ACTION_WORDS.length; i++) {
      if (s.indexOf(MailAi.ACTION_WORDS[i]) >= 0) {
        sc += 2;
      }
    }
    if (MailAi.DATE_RE.test(s)) {
      sc += 3;
    }
    if (MailAi.MONEY_RE.test(s)) {
      sc += 3;
    }
    if (s.indexOf('谢谢') >= 0 || /best|regards|sincerely|kind regards/i.test(s) || s.indexOf('亲爱的') >= 0) {
      sc -= 2;
    }
    return sc;
  }

  private static trimTo(s: string, max: number): string {
    const clean: string = s.replace(/[，,、（(]+$/, '');
    return clean.length > max ? `${clean.substring(0, max)}…` : clean;
  }

  private static bestSentence(mail: MailItem): string {
    const sents: string[] = MailAi.sentences(mail.body);
    if (sents.length === 0) {
      return mail.preview;
    }
    let best: string = sents[0];
    let bestScore: number = -100;
    for (let i = 0; i < sents.length; i++) {
      const sc: number = MailAi.score(sents[i]);
      if (sc > bestScore) {
        bestScore = sc;
        best = sents[i];
      }
    }
    return best;
  }

  static summarize(mail: MailItem): string {
    if (mail.localAiAnalyzed && mail.localAiSummary.length > 0) {
      return mail.localAiSummary;
    }
    if (mail.summary.length > 0) {
      return mail.summary;
    }
    return MailAi.bestSentence(mail);
  }

  private static priority(m: MailItem): number {
    let p: number = 0;
    if (!m.isRead) {
      p += 10;
    }
    if (m.category === '工作' || m.category === '账单') {
      p += 4;
    }
    if (m.isStarred) {
      p += 3;
    }
    return p;
  }

  private static todoOf(mail: MailItem): AiTodo | undefined {
    if (mail.localAiAnalyzed) {
      if (mail.localAiTodo.length === 0) return undefined;
      const localTodo: AiTodo = new AiTodo();
      localTodo.text = mail.localAiTodo;
      localTodo.mailId = mail.id;
      localTodo.fromName = mail.fromName;
      return localTodo;
    }
    const sents: string[] = MailAi.sentences(mail.body);
    for (let i = 0; i < sents.length; i++) {
      const s: string = sents[i];
      if (MailAi.score(s) >= 4 && MailAi.DATE_RE.test(s)) {
        const t: AiTodo = new AiTodo();
        t.text = MailAi.trimTo(s, 30);
        t.mailId = mail.id;
        t.fromName = mail.fromName;
        return t;
      }
    }
    return undefined;
  }

  static insight(mails: MailItem[]): AiInsight {
    const result: AiInsight = new AiInsight();
    const pool: MailItem[] = [];
    for (let i = 0; i < mails.length; i++) {
      pool.push(mails[i]);
    }
    if (pool.length === 0) {
      result.summary = '当前列表没有邮件，点右下角写一封新邮件吧。';
      return result;
    }
    pool.sort((a: MailItem, b: MailItem): number => MailAi.priority(b) - MailAi.priority(a));
    const picks: MailItem[] = [];
    for (let i = 0; i < pool.length && picks.length < 3; i++) {
      picks.push(pool[i]);
    }
    const parts: string[] = [];
    for (let i = 0; i < picks.length; i++) {
      parts.push(MailAi.summarize(picks[i]));
    }
    result.summary = `有 ${picks.length} 封邮件值得优先处理：${parts.join('；')}。`;
    const todos: AiTodo[] = [];
    for (let i = 0; i < pool.length && todos.length < 3; i++) {
      const t: AiTodo | undefined = MailAi.todoOf(pool[i]);
      if (t !== undefined) {
        todos.push(t);
      }
    }
    result.todos = todos;
    return result;
  }

  static search(mails: MailItem[], query: string): MailItem[] {
    const q: string = query.trim().toLowerCase();
    if (q.length === 0) {
      return mails;
    }
    const result: MailItem[] = [];
    for (let i = 0; i < mails.length; i++) {
      const m: MailItem = mails[i];
      if (m.subject.toLowerCase().indexOf(q) >= 0 || m.fromName.toLowerCase().indexOf(q) >= 0 ||
        m.fromAddr.toLowerCase().indexOf(q) >= 0 || m.body.toLowerCase().indexOf(q) >= 0) {
        result.push(m);
      }
    }
    return result;
  }
}
