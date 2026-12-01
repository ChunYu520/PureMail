/** Message fields sent through Microsoft Graph. */
export class OutgoingAttachment {
  name: string = '';
  contentType: string = 'application/octet-stream';
  contentBytes: string = '';
  size: number = 0;
}

export class OutgoingMail {
  to: string = '';
  cc: string = '';
  bcc: string = '';
  subject: string = '';
  body: string = '';
  bodyHtml: string = '';
  attachments: OutgoingAttachment[] = [];
}
