# frozen_string_literal: true

RedmineApp::Application.routes.draw do
  namespace :motor do
    resources :projects, only: [] do
      resources :issues, only: %i[create], controller: 'issues'
    end

    resources :issues, only: %i[create show update] do
      member do
        post :approve
        post :reject
        get  :gates
        get  :audit
      end
    end

    resources :scenarios do
      member do
        post :activate
        post :archive
        post :branch
      end
      resources :issues, only: %i[index], controller: 'scenario_issues'
    end

    resources :activities, only: %i[show create] do
      member do
        put :progress
        get :issues
      end
    end

    resources :drafts, only: %i[create] do
      member do
        put :approve
      end
    end

    get :dashboard, to: 'dashboard#index'
  end
end
