#pragma once
#include <string>
#include <map>
#include <vector>

namespace IDE_AI {

class ProjectKnowledgeGraph {
public:
    ProjectKnowledgeGraph();
    ~ProjectKnowledgeGraph();
    
    void store_build_data(const std::string& report, const std::string& perf);
    void add_dependency(const std::string& from, const std::string& to);
    std::vector<std::string> query_dependencies(const std::string& node);
    void update_node_metadata(const std::string& node, const std::map<std::string, std::string>& metadata);
    
private:
    std::map<std::string, std::vector<std::string>> dependencies_;
    std::map<std::string, std::map<std::string, std::string>> node_metadata_;
};

} // namespace IDE_AI
