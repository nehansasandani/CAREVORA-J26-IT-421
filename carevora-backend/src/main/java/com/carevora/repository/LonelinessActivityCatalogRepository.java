package com.carevora.repository;

import com.carevora.entity.LonelinessActivityCatalogItem;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface LonelinessActivityCatalogRepository extends JpaRepository<LonelinessActivityCatalogItem, Long> {

    Optional<LonelinessActivityCatalogItem> findByCode(String code);

    List<LonelinessActivityCatalogItem> findByActiveTrueOrderByDomainAscIdAsc();
}
