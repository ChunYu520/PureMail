export interface MailDetailParams {
  mailId: string;
  onChanged: () => void;
}

export interface ComposeParams {
  subject: string;
  accountId?: string;
  to?: string;
  cc?: string;
  body?: string;
}

export interface SignatureEditorParams {
  signatureId: string;
  title: string;
  content: string;
  onSaved: () => void;
}
