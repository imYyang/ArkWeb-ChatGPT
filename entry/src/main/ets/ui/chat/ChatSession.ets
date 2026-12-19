export interface ChatRun {
  text: string;
  style: string;
  action: string;
}

export interface BlockContent {
  key: string;
  kind: string;
  text: string;
  runs: ChatRun[];
}

export interface ChatChoice {
  id: string;
  title: string;
  selected: boolean;
  toggle: boolean;
}

interface SessionEvent {
  type: string;
  path: string;
  rows: BlockContent[];
  start: number;
  model: string;
  generating: boolean;
  history: boolean;
  voice: boolean;
  attach: boolean;
  files: string[];
  draft: string;
  title: string;
  options: ChatChoice[];
}

@Observed
export class ChatBlock {
  content: BlockContent;

  constructor(content: BlockContent) {
    this.content = content;
  }
}

/** 以正文块为单位虚拟化，长回答内的代码、公式和段落独立进入可见区。 */
export class ChatFeed implements IDataSource {
  private blocks: ChatBlock[] = [];
  private listeners: Set<DataChangeListener> = new Set<DataChangeListener>();

  totalCount(): number {
    return this.blocks.length;
  }

  getData(index: number): ChatBlock {
    return this.blocks[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    this.listeners.add(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners.delete(listener);
  }

  replace(rows: BlockContent[]): void {
    const previous: Map<string, ChatBlock> = new Map<string, ChatBlock>();
    for (const block of this.blocks) { previous.set(block.content.key, block); }
    this.blocks = rows.map((item: BlockContent): ChatBlock => {
      const existing = previous.get(item.key);
      if (existing === undefined) { return new ChatBlock(item); }
      existing.content = item;
      return existing;
    });
    this.listeners.forEach((listener: DataChangeListener) => listener.onDataReloaded());
  }

  updateTail(start: number, rows: BlockContent[]): void {
    while (this.blocks.length > start + rows.length) {
      this.blocks.pop();
      this.listeners.forEach((listener: DataChangeListener) => listener.onDataDelete(this.blocks.length));
    }
    for (let i = 0; i < rows.length; i++) {
      const index: number = start + i;
      if (index < this.blocks.length) {
        this.blocks[index].content = rows[i];
      } else {
        this.blocks.push(new ChatBlock(rows[i]));
        this.listeners.forEach((listener: DataChangeListener) => listener.onDataAdd(index));
      }
    }
  }
}

@Observed
export class ChatSession {
  readonly feed: ChatFeed = new ChatFeed();
  path: string = '';
  model: string = '';
  draft: string = '';
  generating: boolean = false;
  history: boolean = false;
  voice: boolean = false;
  attach: boolean = false;
  files: string[] = [];
  menu: string = '';
  options: ChatChoice[] = [];
  count: number = 0;
  onContent: (changedThread: boolean) => void = () => {};

  receive(message: string): string {
    const event: SessionEvent = JSON.parse(message);
    if (event.type === 'thread' || event.type === 'tail') {
      const changed: boolean = event.type === 'thread' && event.path !== this.path;
      if (event.type === 'thread') {
        if (changed) {
          this.draft = event.draft.trim().length > 0 ? event.draft : '';
          this.path = event.path;
          this.menu = '';
        }
        this.feed.replace(event.rows);
      } else {
        this.feed.updateTail(event.start, event.rows);
      }
      this.count = this.feed.totalCount();
      this.onContent(changed);
    } else if (event.type === 'tools') {
      this.model = event.model;
      this.generating = event.generating;
      this.history = event.history;
      this.voice = event.voice;
      this.attach = event.attach;
      this.files = event.files;
    } else if (event.type === 'sent') {
      this.draft = '';
      this.files = [];
    } else if (event.type === 'menu') {
      this.options = event.options;
      this.menu = event.title;
    } else if (event.type === 'dismiss' || event.type === 'web') {
      this.menu = '';
      this.options = [];
    }
    return event.type;
  }
}
