import type { Schema, Struct } from '@strapi/strapi';

export interface HighlightProjectHighlight extends Struct.ComponentSchema {
  collectionName: 'components_highlight_project_highlights';
  info: {
    displayName: 'Project Highlight';
  };
  attributes: {
    alt: Schema.Attribute.String;
    description: Schema.Attribute.Text;
    src: Schema.Attribute.String & Schema.Attribute.Required;
    thumbnail: Schema.Attribute.Media<'images' | 'files' | 'videos' | 'audios'>;
    title: Schema.Attribute.String & Schema.Attribute.Required;
    type: Schema.Attribute.Enumeration<
      ['image', 'video', 'youtube', 'external-video']
    > &
      Schema.Attribute.Required;
    videoId: Schema.Attribute.String;
  };
}

export interface ProjectProjects extends Struct.ComponentSchema {
  collectionName: 'components_project_projects';
  info: {
    displayName: 'project';
  };
  attributes: {
    description: Schema.Attribute.String & Schema.Attribute.Required;
    githubLink: Schema.Attribute.String & Schema.Attribute.Required;
    highlights: Schema.Attribute.Component<'highlight.project-highlight', true>;
    liveLink: Schema.Attribute.String;
    logo: Schema.Attribute.Media<'images'>;
    shortDescription: Schema.Attribute.String & Schema.Attribute.Required;
    stack: Schema.Attribute.Text & Schema.Attribute.Required;
    title: Schema.Attribute.String & Schema.Attribute.Required;
  };
}

declare module '@strapi/strapi' {
  export module Public {
    export interface ComponentSchemas {
      'highlight.project-highlight': HighlightProjectHighlight;
      'project.projects': ProjectProjects;
    }
  }
}
